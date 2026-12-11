#!/usr/bin/env Rscript

# Rapporto mensile ai referenti.
#
# Legge il registro delle richieste, il log delle creazioni e quello di ogni
# riga attiva, e la directory del tenant; calcola le voci del mese e manda a
# ogni referente il suo rapporto, a IT quello delle righe senza referente.
# E' una lavorazione sua, separata dal giro e dall'osservatore: un rapporto
# non partito non deve sembrare un canale guasto, e il suo record ha una
# tabella sua.
#
# Legge e manda posta, e basta: non scrive nel registro e non tocca Entra.
# Alle istanze col modulo chiede solo `accounts`, con i segreti che il giro
# usa; un'istanza non letta non ferma niente. Al servizio di posta, oltre a
# mandare, chiede le liste di soppressione con una chiave di sola lettura
# (dalla 0.26.0): una lettura mancata non ferma niente. Al log della regola
# sugli account mai usati chiede, con una query, le azioni che ha fatto
# (dalla 0.30.0): anche qui una lettura mancata non ferma niente.
# Una guardia in tests/testthat/test-runner-guardie.R lo tiene tale, su
# questo file e su tutto cio' che il pacchetto raggiunge da
# provisioning_report().
#
# Gira ogni giorno, non una volta al mese: un allarme sui log guarda indietro
# al piu' due giorni, e una lavorazione mensile non si sorveglia con
# l'assenza di un record. Ogni giorno lascia il record; dal primo del mese
# manda il rapporto del mese prima a chi non l'ha ancora ricevuto. Il
# registro degli invii, un file per mese nella StateDirectory dell'unita', e'
# cio' che dice chi l'ha gia' ricevuto.
#
# Come per il giro, la decisione la prende il pacchetto e non questo file:
# qui ci sono l'ambiente, il Key Vault, l'inventario e la stampa.
#
# Nessun nome che identifichi una risorsa sta in questo file: il repository e'
# pubblico. Arrivano tutti dall'ambiente dell'unita' o dall'inventario sulla
# macchina; i soli valori di riserva sono percorsi sul disco.
#
# Uso:
#
#   Rscript runner-rapporto.R                 # il mese che da' l'orologio
#   Rscript runner-rapporto.R --mese 2026-10  # un mese forzato, a mano
#
# Il mese forzato e' un argomento e non una variabile, apposta: l'unita' del
# timer non passa argomenti, quindi un mese forzato non puo' restare acceso
# per sbaglio nel file d'ambiente che le tre lavorazioni condividono, dove
# fermerebbe ogni invio vero in silenzio. Un'esecuzione col mese forzato non
# scrive nel registro degli invii, e con la posta accesa vuole il
# dirottamento: e' un collaudo, e il mese che mostra di norma non e' finito.
# Un'esecuzione dirottata sul mese dell'orologio tiene invece un registro
# degli invii suo, accanto a quello vero: anche il collaudo manda una volta.

suppressMessages(library(ubep.azure))

INVENTARIO <- Sys.getenv(
  "UBEP_INVENTARIO",
  "/etc/ubep-provisioning/istanze.json"
)
KEYVAULT <- Sys.getenv("UBEP_KEYVAULT")
GRAPH <- Sys.getenv("UBEP_GRAPH")

# La StateDirectory dell'unita' (StateDirectory=ubep-rapporto): systemd la
# crea e la passa in STATE_DIRECTORY. Il valore di riserva e' lo stesso
# percorso, per un'esecuzione lanciata fuori dall'unita'. Con piu' di una
# StateDirectory systemd le separa con i due punti: vale la prima.
STATO <- strsplit(Sys.getenv("STATE_DIRECTORY"), ":", fixed = TRUE)[[1L]]
STATO <- if (length(STATO) > 0L && nzchar(STATO[[1L]])) {
  STATO[[1L]]
} else {
  "/var/lib/ubep-rapporto"
}

if (!nzchar(KEYVAULT)) {
  stop(
    "UBEP_KEYVAULT non e' impostata: senza il nome del Key Vault non si ",
    "legge il token del registro.",
    call. = FALSE
  )
}

# --- argomenti --------------------------------------------------------------

argomenti <- commandArgs(trailingOnly = TRUE)
MESE <- NULL
if (length(argomenti) > 0L) {
  if (identical(argomenti[[1L]], "--mese") && length(argomenti) == 2L) {
    MESE <- argomenti[[2L]]
  } else if (length(argomenti) == 1L &&
               startsWith(argomenti[[1L]], "--mese=")) {
    MESE <- sub("^--mese=", "", argomenti[[1L]])
  } else {
    # Un argomento scritto male non diventa un'esecuzione vera: chi voleva
    # forzare il mese e ha sbagliato a scriverlo manderebbe i rapporti del
    # mese dell'orologio, a tutti.
    stop(
      "argomenti non riconosciuti: ", paste(argomenti, collapse = " "),
      ". L'unico ammesso e' --mese AAAA-MM.",
      call. = FALSE
    )
  }
}

# --- posta ------------------------------------------------------------------

# Variabili proprie e non quelle del giro: le lavorazioni condividono lo
# stesso file d'ambiente, e un dirottamento acceso per collaudare il rapporto
# dirotterebbe anche gli esiti del canale. Spenta di default, come la posta
# del giro: installare il pacchetto non fa partire nessuna mail.
POSTA <- identical(Sys.getenv("UBEP_RAPPORTO_POSTA"), "1")
POSTA_A <- Sys.getenv("UBEP_RAPPORTO_POSTA_A")

# Mittente, copia e risposte sono quelli del giro: la stessa identita'
# verificata, e IT in copia. UBEP_POSTA_COPIA e' anche il destinatario del
# rapporto a IT.
POSTA_DA <- Sys.getenv("UBEP_POSTA_DA")
POSTA_COPIA <- Sys.getenv("UBEP_POSTA_COPIA")
POSTA_RISPOSTE <- Sys.getenv("UBEP_POSTA_RISPOSTE")

# Le utenze REDCap che possiedono il token del registro, le stesse del giro
# (decisione del 2026-10-17): una sola, o la nuova e la vecchia mentre il
# token cambia di mano. Solo le loro scritture di owned_by passano una riga a
# un altro referente. Stanno sulla macchina e non qui, perche' il repository
# e' pubblico. E' un elenco separato da virgole, letto come nel giro. Gli
# spazi ai bordi di ogni voce si tolgono e le voci vuote si scartano: una
# variabile fatta di soli spazi e virgole e' una variabile che manca.
CANALE_UTENTE <- trimws(strsplit(
  Sys.getenv("UBEP_CANALE_UTENTE"), ",", fixed = TRUE
)[[1L]])
CANALE_UTENTE <- CANALE_UTENTE[nzchar(CANALE_UTENTE)]

# Le utenze IT che approvano una modifica su qualunque riga, le stesse del
# giro e lette dalla stessa variabile del file d'ambiente comune. Il rapporto
# legge dal log il nome con cui e' stata eseguita una riga ferma col sigillo
# mosso, e un'approvazione dice quali scritture l'esecuzione copriva: senza
# l'elenco una modifica approvata da IT verrebbe saltata, e il nome letto
# sarebbe quello di prima. Senza la variabile approva solo il proprietario,
# come nel giro.
APPROVATORI_IT <- trimws(strsplit(
  Sys.getenv("UBEP_APPROVATORI_IT"), ",", fixed = TRUE
)[[1L]])
APPROVATORI_IT <- APPROVATORI_IT[nzchar(APPROVATORI_IT)]

if (POSTA && !nzchar(POSTA_DA)) {
  stop(
    "UBEP_RAPPORTO_POSTA=1 senza UBEP_POSTA_DA: senza mittente ogni ",
    "messaggio verrebbe rifiutato.",
    call. = FALSE
  )
}

# Senza l'utenza del canale il pacchetto non crede a nessuna scrittura di
# owned_by: un rapporto che la dimenticasse manderebbe ogni riga al suo
# creatore, anche quella passata a un altro referente, senza dirlo.
if (length(CANALE_UTENTE) == 0L) {
  stop(
    "UBEP_CANALE_UTENTE non e' impostata: senza l'utenza del canale il ",
    "rapporto non sa a chi e' passata una riga.",
    call. = FALSE
  )
}

if (!is.null(MESE) && POSTA && !nzchar(POSTA_A)) {
  stop(
    "--mese con UBEP_RAPPORTO_POSTA=1 vuole UBEP_RAPPORTO_POSTA_A: un mese ",
    "forzato e' un collaudo, e senza dirottamento i rapporti di un mese ",
    "magari non finito andrebbero ai referenti veri.",
    call. = FALSE
  )
}

# --- identita' gestita ------------------------------------------------------

token_imds <- function(risorsa) {
  risposta <- httr2::request(
    "http://169.254.169.254/metadata/identity/oauth2/token"
  ) |>
    httr2::req_url_query(`api-version` = "2018-02-01", resource = risorsa) |>
    httr2::req_headers(Metadata = "true") |>
    httr2::req_perform()

  httr2::resp_body_json(risposta)[["access_token"]]
}

segreto_da_keyvault <- function(nome, token) {
  risposta <- httr2::request(
    paste0("https://", KEYVAULT, ".vault.azure.net/secrets/", nome)
  ) |>
    httr2::req_url_query(`api-version` = "7.4") |>
    httr2::req_headers(Authorization = paste("Bearer", token)) |>
    httr2::req_perform()

  httr2::resp_body_json(risposta)[["value"]]
}

# --- inventario -------------------------------------------------------------

if (!file.exists(INVENTARIO)) {
  stop("inventario non trovato: ", INVENTARIO, call. = FALSE)
}
inventario <- jsonlite::fromJSON(INVENTARIO, simplifyVector = FALSE)

registro <- inventario[["registro"]]
if (is.null(registro[["host"]]) || is.null(registro[["segreto"]])) {
  stop(
    "l'inventario non descrive il registro: servono `registro.host` e ",
    "`registro.segreto`, cioe' dove sta il progetto delle richieste e sotto ",
    "quale nome vive il suo token in Key Vault.",
    call. = FALSE
  )
}

con_modulo <- inventario[["con_modulo"]]
if (length(con_modulo) == 0L) {
  stop("l'inventario non elenca nessuna istanza con il modulo", call. = FALSE)
}

# --- il rapporto ------------------------------------------------------------

token <- token_imds("https://vault.azure.net")

# Il token di Graph si chiede solo se c'e' l'endpoint su cui spenderlo, come
# nel giro. Senza, il pacchetto riporta la directory come non letta e il
# record lo dice, invece di morire qui sull'IMDS. Basta `User.Read.All`, gia'
# concesso: i tre campi che il rapporto legge non chiedono altro.
token_graph <- if (nzchar(GRAPH)) {
  token_imds("https://graph.microsoft.com")
} else {
  ""
}

# Le istanze che il rapporto puo' interrogare, solo per `accounts`: come nel
# giro, un segreto che non si riesce a leggere e' un NA e non un'eccezione. Il
# rapporto sa gia' dire che un server non letto non ferma niente.
nomi <- vapply(con_modulo, function(i) as.character(i[["nome"]]), character(1))
host <- vapply(con_modulo, function(i) as.character(i[["host"]]), character(1))
names(host) <- nomi

segreti <- vapply(con_modulo, function(istanza) {
  tryCatch(
    segreto_da_keyvault(istanza[["segreto"]], token),
    error = function(e) NA_character_
  )
}, character(1))
names(segreti) <- nomi

registro_token <- segreto_da_keyvault(registro[["segreto"]], token)

# La chiave del servizio di posta resta dentro la chiusura, come nel giro:
# il pacchetto sa che c'e' una funzione a cui chiedere di mandare, e non vede
# mai la chiave.
mailer <- if (POSTA) {
  chiave <- segreto_da_keyvault(registro[["segreto_posta"]], token)
  function(to, cc, subject, body, attachments = NULL) {
    ubep.azure:::mail_send(
      api_key = chiave, from = POSTA_DA, to = to, subject = subject,
      body = body, cc = cc, attachments = attachments,
      reply_to = if (nzchar(POSTA_RISPOSTE)) POSTA_RISPOSTE else NULL
    )
  }
} else {
  NULL
}

# Le liste di soppressione del servizio di posta, lette ogni giorno con una
# chiave sua, di sola lettura, il cui nome sta nell'inventario accanto a
# quello della chiave che manda. Come quella, resta dentro la chiusura: il
# pacchetto sa che c'e' una funzione a cui chiedere le liste, e non vede mai
# la chiave. Un nome assente o un segreto che non si legge non fermano il
# rapporto: la lettura manca, `soppressioni_lette` e' falso, e lo dice la
# sua regola. Indipendente da UBEP_RAPPORTO_POSTA: leggere non manda niente.
soppressioni <- local({
  nome <- registro[["segreto_soppressioni"]]
  chiave <- if (is.null(nome) || !nzchar(as.character(nome))) {
    message(
      "l'inventario non nomina `registro.segreto_soppressioni`: le liste ",
      "di soppressione non si leggono."
    )
    NULL
  } else {
    tryCatch(
      segreto_da_keyvault(as.character(nome), token),
      error = function(e) {
        message(
          "il segreto delle soppressioni non si legge: ", conditionMessage(e)
        )
        NULL
      }
    )
  }
  if (is.null(chiave) || !nzchar(chiave)) {
    NULL
  } else {
    function() ubep.azure:::suppression_read(api_key = chiave)
  }
})

# Le azioni della regola sugli account mai usati, lette dal log nel contesto
# della risorsa Automation che la esegue (dalla 0.30.0): per avvisare il
# referente quando la regola ha sostituito una chiave, e per la riga del
# rapporto mensile di IT. La risorsa e il runbook stanno sulla macchina, nel
# file d'ambiente del servizio, e non qui: il repository e' pubblico. Senza
# le due variabili la lettura e' spenta, senza errori, e si puo' installare
# prima che l'identita' abbia il permesso di leggere. Con le variabili, una
# lettura che non riesce (il permesso che manca, la rete) e'
# REGOLA_NON_LEGGIBILE e il resto del rapporto procede. Il token si chiede
# dentro la chiusura, quando il pacchetto legge: un IMDS che non risponde e'
# una lettura mancata, non un rapporto fermo.
REGOLA_RISORSA <- Sys.getenv("UBEP_REGOLA_RISORSA")
REGOLA_RUNBOOK <- Sys.getenv("UBEP_REGOLA_RUNBOOK")
regola <- if (nzchar(REGOLA_RISORSA) && nzchar(REGOLA_RUNBOOK)) {
  function(timespan) {
    ubep.azure:::rule_log_read(
      token = token_imds("https://api.loganalytics.io"),
      resource = REGOLA_RISORSA, runbook = REGOLA_RUNBOOK,
      timespan = timespan
    )
  }
} else {
  NULL
}

# `approvers` c'e' dalla 0.25.0, `suppressions` dalla 0.26.0 e `rule` dalla
# 0.30.0: un pacchetto piu' vecchio rifiuta l'argomento e la lavorazione esce
# con un errore, senza record. Per questo si installa prima il pacchetto e
# poi questo file, e al ritorno il contrario.
esito <- ubep.azure:::provisioning_report(
  register_url = as.character(registro[["host"]]),
  register_token = registro_token,
  graph_token = token_graph,
  graph_url = GRAPH,
  ledger_dir = STATO,
  now = Sys.time(),
  month = MESE,
  mailer = mailer,
  redirect_to = if (nzchar(POSTA_A)) POSTA_A else NULL,
  copy_to = if (nzchar(POSTA_COPIA)) POSTA_COPIA else NULL,
  channel_account = CANALE_UTENTE,
  hosts = host,
  secrets = segreti,
  approvers = APPROVATORI_IT,
  suppressions = soppressioni,
  rule = regola
)

# Il record e' anche il riassunto sullo standard output: cio' che si stampa e
# cio' che si emette sono lo stesso oggetto. Il dettaglio per rapporto va
# sullo standard error, con i destinatari, e non entra nel record: il record
# va in un workspace e ci resta, e porta solo conteggi e codici.
record <- ubep.azure:::report_record(esito, POSTA)
record[["TimeGenerated"]] <- format(
  Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"
)

json <- ubep.azure:::run_record_json(record)
cat(json, "\n")

if (nrow(esito[["rapporti"]]) > 0L) {
  utils::write.table(
    esito[["rapporti"]],
    file = stderr(), sep = "\t", quote = FALSE, row.names = FALSE
  )
}

# Gli indirizzi in soppressione, con la lista, la classe, le righe, la data
# della voce e il motivo del servizio: nel journal e mai nel record, come la
# tabella dei rapporti qui sopra. E' cio' che IT legge quando suona una delle
# regole delle soppressioni.
if (nrow(esito[["soppressioni"]]) > 0L) {
  message("soppressioni:")
  utils::write.table(
    esito[["soppressioni"]],
    file = stderr(), sep = "\t", quote = FALSE, row.names = FALSE
  )
}

# Gli avvisi della regola, con il tipo, il referente, quante persone e
# l'esito: nel journal e mai nel record, come le due tabelle qui sopra.
if (nrow(esito[["avvisi"]]) > 0L) {
  message("avvisi della regola:")
  utils::write.table(
    esito[["avvisi"]],
    file = stderr(), sep = "\t", quote = FALSE, row.names = FALSE
  )
}

# --- emissione --------------------------------------------------------------

# Alla fine e non all'inizio, come nelle altre due lavorazioni: un record
# scritto all'inizio direbbe solo che il processo e' partito. L'allarme
# sull'assenza guarda `registro_letto` e `directory_letta`, non l'esistenza
# del record. Variabili proprie, perche' il rapporto scrive nella sua
# tabella: le regole del giro e dell'osservatore guardano l'ultimo record
# della loro senza chiedersi chi l'abbia scritto.
DCE <- Sys.getenv("UBEP_DCE")
DCR <- Sys.getenv("UBEP_DCR_RAPPORTO")
STREAM <- Sys.getenv("UBEP_STREAM_RAPPORTO")

emesso <- TRUE

if (nzchar(DCE) && nzchar(DCR) && nzchar(STREAM)) {
  emesso <- tryCatch(
    {
      token <- token_imds("https://monitor.azure.com")

      httr2::request(
        paste0(DCE, "/dataCollectionRules/", DCR, "/streams/", STREAM)
      ) |>
        httr2::req_url_query(`api-version` = "2023-01-01") |>
        httr2::req_headers(
          Authorization = paste("Bearer", token),
          `Content-Type` = "application/json"
        ) |>
        httr2::req_body_raw(paste0("[", json, "]")) |>
        httr2::req_perform()

      TRUE
    },
    error = function(e) {
      message("emissione fallita: ", conditionMessage(e))
      FALSE
    }
  )
}

# Un'emissione fallita, una lettura mancata o un rapporto non partito escono
# dal codice d'uscita, cosi' il timer li registra.
if (!emesso || length(esito[["errori"]]) > 0L) {
  quit(status = 1L)
}
