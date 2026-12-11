#!/usr/bin/env Rscript

# Giro del canale di autorizzazione.
#
# Legge il registro delle richieste, chiede a ogni istanza servita lo stato
# delle coppie che le riguardano, e riporta nel registro il solo esito. E' un
# job suo, separato dall'osservatore: osservare e agire hanno cadenze diverse e
# conseguenze diverse, e un guasto nell'uno non deve fermare l'altro. Per la
# stessa ragione la guardia che vieta all'osservatore di scrivere resta dov'e'
# ed e' intatta -- quel runner continua a essere un lettore.
#
# La decisione la prende il pacchetto, non questo file: qui c'e' l'ambiente,
# il Key Vault, l'inventario e la stampa. Se una riga di questo script decide
# qualcosa, e' nel posto sbagliato.
#
# La scrittura si chiede e non si eredita: senza UBEP_SCRITTURA=1 il giro
# simula, e ogni riga del registro riporta `simulated` con `applied_as` che
# mostra che cosa succederebbe. E' il punto 1 del rollout, ed e' anche lo
# strumento con cui i referenti leggono il canale prima che scriva.
#
# Nessun nome che identifichi una risorsa sta in questo file: il repository e'
# pubblico. Arrivano tutti dall'ambiente dell'unita' o dall'inventario sulla
# macchina, fuori da git. Quindi nessun valore di riserva, salvo il percorso
# dell'inventario, che e' un percorso sul disco e non un nome dentro la
# sottoscrizione.

suppressMessages(library(ubep.azure))

INVENTARIO <- Sys.getenv(
  "UBEP_INVENTARIO",
  "/etc/ubep-provisioning/istanze.json"
)
KEYVAULT <- Sys.getenv("UBEP_KEYVAULT")

# L'endpoint di Microsoft Graph, da cui il giro legge la directory per sapere
# chi e' la persona che una riga nomina. Senza, la spazzata non parte e ogni
# riga prende un errore di trasporto invece di un verdetto -- e' il pacchetto a
# dirlo, non questo file, che si limita a passare quello che trova. Nessun
# valore di riserva: e' un endpoint, e un endpoint scritto dentro un
# repository pubblico e' un endpoint pubblicato.
GRAPH <- Sys.getenv("UBEP_GRAPH")

if (!nzchar(KEYVAULT)) {
  stop(
    "UBEP_KEYVAULT non e' impostata: senza il nome del Key Vault non si ",
    "legge nessun segreto, e il giro direbbe che la flotta e' irraggiungibile.",
    call. = FALSE
  )
}

SCRITTURA <- identical(Sys.getenv("UBEP_SCRITTURA"), "1")

# La posta non e' un interruttore, e' un contratto, e la differenza va detta
# perche' non e' intuitiva: con "manda prima, scrivi dopo" una posta
# semplicemente spenta bloccherebbe ogni scrittura nel registro. Quindi senza
# questa variabile il giro fa esattamente quello che faceva prima -- calcola,
# scrive, non manda -- e con essa una riga entra nel registro solo se la sua
# notizia e' partita. E' spenta di default, cosi' installare il pacchetto non
# fa partire nessuna mail al timer successivo.
POSTA <- identical(Sys.getenv("UBEP_POSTA"), "1")

# Il dirottamento serve a collaudare sui dati veri senza scrivere a nessun
# referente: ogni destinatario diventa questo indirizzo, e il corpo dichiara a
# chi sarebbe andato. Il record del giro riporta che e' attivo, cosi' un
# dirottamento dimenticato si vede nella telemetria invece di far smettere in
# silenzio la posta a tutti.
POSTA_A <- Sys.getenv("UBEP_POSTA_A")

# Il mittente e' obbligato: e' l'unica identita' verificata sull'account del
# servizio di posta, e qualunque altro indirizzo viene rifiutato. Nessun valore
# di riserva, qui come per il resto: un indirizzo scritto dentro un repository
# pubblico e' un indirizzo pubblicato.
POSTA_DA <- Sys.getenv("UBEP_POSTA_DA")
POSTA_COPIA <- Sys.getenv("UBEP_POSTA_COPIA")
POSTA_RISPOSTE <- Sys.getenv("UBEP_POSTA_RISPOSTE")

# Le utenze IT che approvano una modifica su qualunque riga, come il suo
# proprietario (decisione del 2026-10-15): nomi utente REDCap separati da
# virgole. L'elenco sta sulla macchina e non qui, perche' il repository e'
# pubblico. Senza la variabile approva solo il proprietario della riga.
APPROVATORI_IT <- trimws(strsplit(
  Sys.getenv("UBEP_APPROVATORI_IT"), ",", fixed = TRUE
)[[1L]])
APPROVATORI_IT <- APPROVATORI_IT[nzchar(APPROVATORI_IT)]

# Le utenze REDCap che possiedono il token del registro (decisione del
# 2026-10-17): una sola, o la nuova e la vecchia mentre il token cambia di
# mano, e le scritture della vecchia restano credute finche' e' nell'elenco.
# Il giro crede alle scritture di owned_by e dei sigilli di queste utenze e
# di nessun'altra: riconoscerle da cio' che scrivono lascerebbe passare per
# canale chi importa owned_by su una riga nuova. Stanno sulla macchina e non
# qui, perche' il repository e' pubblico. E' un elenco separato da virgole.
# Gli spazi ai bordi di ogni voce si tolgono e le voci vuote si scartano: una
# variabile fatta di soli spazi e virgole e' una variabile che manca.
CANALE_UTENTE <- trimws(strsplit(
  Sys.getenv("UBEP_CANALE_UTENTE"), ",", fixed = TRUE
)[[1L]])
CANALE_UTENTE <- CANALE_UTENTE[nzchar(CANALE_UTENTE)]

# Ci si ferma qui e non alla prima mail rifiutata. Senza mittente ogni
# messaggio verrebbe respinto, quindi nessuna riga sarebbe scritta: il giro
# girerebbe a vuoto riportando esiti che non arrivano da nessuna parte, e il
# guasto somiglierebbe a un servizio di posta rotto invece che a una variabile
# che manca.
if (POSTA && !nzchar(POSTA_DA)) {
  stop(
    "UBEP_POSTA=1 senza UBEP_POSTA_DA: senza mittente ogni messaggio ",
    "verrebbe rifiutato, e con esso si fermerebbe la scrittura nel registro.",
    call. = FALSE
  )
}

# Per la stessa ragione la copia a IT: l'esito di una riga di cui il giro non
# stabilisce il referente va solo a IT, e senza copia non partirebbe, quindi
# la riga non sarebbe scritta e nessuno lo saprebbe.
if (POSTA && !nzchar(POSTA_COPIA)) {
  stop(
    "UBEP_POSTA=1 senza UBEP_POSTA_COPIA: l'esito di una riga senza ",
    "referente stabilito va solo a IT, e senza copia non partirebbe.",
    call. = FALSE
  )
}

# Il benvenuto parte con le istruzioni del primo accesso in allegato, e un
# benvenuto perso non si ritenta: un account nato senza le istruzioni costa
# piu' di un giro saltato. Prima di qualunque segreto, di qualunque account e
# del record del giro, quindi, i due file installati devono esserci e avere lo
# sha256 approvato; se no ci si ferma qui, con il nome del file, e il giro
# mancato lo vede l'allarme sull'assenza.
if (POSTA) {
  tryCatch(
    ubep.azure:::mail_welcome_attachments_check(),
    error = function(e) stop(conditionMessage(e), call. = FALSE)
  )
}

# Senza l'utenza del canale il pacchetto non crede a nessuna scrittura di
# owned_by e nessuna riga passa: un giro che la dimenticasse terrebbe ogni
# riga al suo creatore senza dirlo.
if (length(CANALE_UTENTE) == 0L) {
  stop(
    "UBEP_CANALE_UTENTE non e' impostata: senza l'utenza del canale il ",
    "giro non sa a quali scritture di owned_by credere.",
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

# I banchi, letti come li legge l'osservatore. Prima di creare un account il
# giro chiede alle istanze di produzione se REDCap conosce gia' il nome (dalla
# 0.26.0), e un banco non si interroga mai: sui banchi non ci sono persone
# vere, e un banco spento fermerebbe ogni creazione. Il campo assente, o con
# un valore che non sia esattamente `true`, vale produzione: nel dubbio
# un'istanza si interroga.
banchi <- vapply(
  Filter(function(x) isTRUE(x[["banco"]]), con_modulo),
  function(x) as.character(x[["nome"]]),
  character(1)
)

# L'elenco delle scelte del campo `server`, nell'ordine in cui il registro le
# porta: l'ordine e' parte del valore, perche' il confronto e' sulla stringa
# intera. Se manca, il confronto giudica le altre colonne e dichiara di non
# aver potuto guardare questa -- che e' meno di un cancello e piu' di un verde
# non guadagnato.
flotta <- inventario[["flotta"]]
flotta <- if (is.null(flotta)) {
  NULL
} else {
  vapply(flotta, as.character, character(1))
}

# --- il giro ----------------------------------------------------------------

token <- token_imds("https://vault.azure.net")

# La stessa identita' gestita, un'altra risorsa: i due permessi su Graph sono
# `User.Read.All` e `User.Create`, e nessuno dei due consente di modificare,
# disabilitare o cancellare un utente che esiste gia'.
#
# Il token si chiede solo se c'e' l'endpoint su cui spenderlo. Senza, chiederlo
# lo stesso sposterebbe il guasto sull'IMDS: il giro morirebbe qui con un
# messaggio che nessuno legge, invece di riportare su ogni riga che la spazzata
# non e' partita.
token_graph <- if (nzchar(GRAPH)) {
  token_imds("https://graph.microsoft.com")
} else {
  ""
}

nomi <- vapply(con_modulo, function(i) as.character(i[["nome"]]), character(1))
host <- vapply(con_modulo, function(i) as.character(i[["host"]]), character(1))
names(host) <- nomi

# Un segreto che non si riesce a leggere e' un NA, non un'eccezione: le altre
# istanze vanno servite lo stesso, e il giro sa gia' dire che cosa significa un
# segreto illeggibile per le righe che lo riguardano.
segreti <- vapply(con_modulo, function(istanza) {
  tryCatch(
    segreto_da_keyvault(istanza[["segreto"]], token),
    error = function(e) NA_character_
  )
}, character(1))
names(segreti) <- nomi

registro_token <- segreto_da_keyvault(registro[["segreto"]], token)

# Il nome della chiave sta nell'inventario come gli altri segreti, e il valore
# resta in Key Vault. Il mailer e' una chiusura, e la forma non e' un vezzo: il
# pacchetto sa che esiste una funzione a cui chiedere di mandare e non sa da
# dove esce la posta, mentre questo file sa da dove esce la posta e non vede
# mai che cosa ci passa dentro. E' cio' che permette alla guardia sul runner di
# restare com'e' -- la credenziale non esce dalla funzione che la genera.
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

esito <- ubep.azure:::provisioning_reconcile(
  register_url = as.character(registro[["host"]]),
  register_token = registro_token,
  hosts = host,
  secrets = segreti,
  graph_token = token_graph,
  graph_url = GRAPH,
  instances = flotta,
  dry_run = !SCRITTURA,
  mailer = mailer,
  redirect_to = if (nzchar(POSTA_A)) POSTA_A else NULL,
  copy_to = if (nzchar(POSTA_COPIA)) POSTA_COPIA else NULL,
  reply_to = if (nzchar(POSTA_RISPOSTE)) POSTA_RISPOSTE else NULL,
  approvers = APPROVATORI_IT,
  channel_account = CANALE_UTENTE,
  banchi = banchi,
  at = format(Sys.time(), "%Y-%m-%d %H:%M", tz = "UTC")
)

# Il record del giro, che e' anche il riassunto sullo standard output: cio' che
# si stampa e cio' che si emette sono lo stesso oggetto, quindi non possono
# divergere. Il dettaglio per riga resta sullo standard error, cosi' l'uno e'
# incollabile in una pipe e l'altro leggibile da chi guarda un giro singolo.
#
# Che cosa entri nel record lo decide il pacchetto, non questo file: qui c'e'
# solo il momento in cui si costruisce e la via per cui esce.
record <- ubep.azure:::round_record(esito, SCRITTURA, POSTA)

# Log Analytics vuole `TimeGenerated`: entra nel record prima della
# serializzazione invece di essere incollato nel JSON dopo, perche' incollare
# stringhe dentro JSON gia' formato e' il modo di rompersi su un valore che
# contiene una parentesi.
record[["TimeGenerated"]] <- format(
  Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"
)

json <- ubep.azure:::run_record_json(record)
cat(json, "\n")

if (nrow(esito[["esiti"]]) > 0L) {
  utils::write.table(
    esito[["esiti"]],
    file = stderr(), sep = "\t", quote = FALSE, row.names = FALSE
  )
}

# --- emissione ---------------------------------------------------------------

# Il record si emette alla FINE del giro, come quello dell'osservatore e per la
# stessa ragione: un record scritto all'inizio direbbe "il processo e' partito",
# e un giro che parte, si ferma sul dizionario e termina soddisferebbe l'allarme
# sull'assenza. Per questo il record porta `registro_letto` e l'allarme guarda
# quello, non l'esistenza del record.
#
# Le variabili sono distinte da quelle dell'osservatore perche' le due
# lavorazioni condividono lo stesso EnvironmentFile e scrivono in due tabelle
# diverse. Le due tabelle non sono un vezzo: le regole d'allarme
# dell'osservatore interrogano la sua senza chiedersi chi abbia scritto il
# record, e cinque di esse guardano l'ultimo record della tabella -- un record
# del canale nella stessa tabella le renderebbe una rossa fissa e tre cieche.
DCE <- Sys.getenv("UBEP_DCE")
DCR <- Sys.getenv("UBEP_DCR_CANALE")
STREAM <- Sys.getenv("UBEP_STREAM_CANALE")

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

# Un'emissione fallita non e' silenziosa: esce dal codice d'uscita, cosi' il
# timer la registra e il giro non risulta riuscito per intero.
if (!emesso || length(esito[["errori"]]) > 0L || isTRUE(esito[["fermato"]])) {
  quit(status = 1L)
}
