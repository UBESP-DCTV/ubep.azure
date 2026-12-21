# Manutenzione del canale di autorizzazione

Questa guida è per chi mantiene il canale: oggi noi, domani chi verrà
dopo. Risponde a «da dove arriva questo valore e che cosa si rompe se lo
cambio», che è una domanda diversa da quella di chi compila una
richiesta — per quella ci sono le work instruction nella cartella
condivisa.

**Questa guida nomina i ruoli, non i valori.** «L’istanza che ospita il
registro», «la macchina da cui gira il job», «il segreto del registro in
Key Vault». Il repository è pubblico, quindi ogni volta che servirebbe
un valore concreto qui si trova il *nome del parametro* e il rimando al
foglio dei parametri di esercizio, che vive nella cartella condivisa.
Dei segreti si cita il nome sotto cui stanno, mai il contenuto: il nome
è un indirizzo, non una credenziale.

## 1. Che cos’è il canale

**Sette pezzi, ciascuno con un mestiere.** Nessuno dei sette sta per «il
canale» da solo, e buona parte dei guasti che si vedono in esercizio
sono guasti di *giunzione* fra due di essi.

**Il registro delle richieste.** Un progetto REDCap su un’istanza
dedicata, dove i referenti scrivono chi deve avere che cosa. Il registro
*dichiara delle richieste*; non descrive la realtà. Una coppia che
esiste su un’istanza e non compare nel registro non significa niente —
in particolare non significa «da revocare». È anche la coda di lavoro:
non ce n’è una seconda, e il §4 dice perché.

**Il modulo REDCap.** Codice PHP installato sulle istanze servite.
Espone tre operazioni — leggere lo stato di una coppia, asserire dei
diritti, revocarli — dietro un segreto condiviso e una lista di
indirizzi ammessi. È l’unico pezzo che tocca `\UserRights`, e l’unico
che calcola le due impronte: quella della superficie di REDCap e quella
della propria lista di indirizzi. Vive in `inst/redcap-module/` **dentro
questo repository**, e
[`build_redcap_module()`](https://ubesp-dctv.github.io/ubep.azure/reference/build_redcap_module.md)
ne costruisce l’archivio prendendo il numero di versione da
`DESCRIPTION`: le cartelle numerate sulle istanze sono deployment, non
sorgenti.

**Il client R.** Questo pacchetto. Parla al modulo, risolve le identità,
valida le richieste, calcola il confronto fra desiderato e reale, decide
che cosa dichiarare al modulo quando chiede di scrivere, compone le
notifiche e scrive gli esiti.

**Il perimetro.** Una macchina virtuale dedicata in Azure, con identità
gestita, da cui partono due lavorazioni separate — l’osservatore e il
giro del canale. Sul disco della macchina non c’è nessun segreto: il
token si chiede al servizio di metadati dell’istanza, che risponde solo
a chi gira su quella macchina, e con quel token si legge il Key Vault.
L’indirizzo pubblico della macchina è statico per necessità e non per
comodità — è l’unica voce ammessa nelle liste di indirizzi delle
istanze, e cambiarlo le chiude tutte insieme.

**L’anagrafica.** Microsoft Entra, letta via Graph con l’identità
gestita. Serve a due cose: stabilire **chi sia** la persona nominata in
una richiesta, e crearle un’utenza quando non ne ha. I permessi
applicativi sono **due e nessun altro** — leggere gli utenti e crearne —
e la scelta è deliberata: nessuno dei due consente di modificare,
disabilitare o cancellare un’utenza che esiste, né di toccarne le
credenziali. Chi un giorno aggiungesse un terzo permesso sta allargando
quel confine, e questa frase è ciò che glielo dice.

**Il servizio di posta.** Un servizio esterno a cui il giro consegna i
messaggi. Il pacchetto non sa da dove esce la posta: riceve una
*chiusura* a cui chiedere di mandare, e chi la costruisce è la
lavorazione, che legge la chiave dal Key Vault e non la lascia uscire
dalla funzione che la usa. Il servizio risponde «presa in carico», non
«consegnata»: un rimbalzo avviene dopo, in modo asincrono, e non torna
dentro il giro.

**La telemetria e gli allarmi.** Ogni esecuzione di **entrambe** le
lavorazioni lascia un record in un workspace di Log Analytics,
attraverso un punto di raccolta e una regola di raccolta. Le due
lavorazioni **non condividono la tabella**, quindi non condividono
nessuna regola: una regola del canale non può leggere un record
dell’osservatore, e viceversa. L’elenco delle regole attive, con le
gravità e le finestre, è nel foglio dei parametri di esercizio, e un
numero scritto qui invecchierebbe a ogni rilascio che ne aggiunge una.
La 0.21.0 ne aggiunge due al canale, una sugli accessi persi (passo 5
del suo rilascio, §5) e una sulle scritture non registrate.

         referenti                              chi mantiene
             |                                        |
             v                                        v
      +--------------+                      +----------------------+
      | registro     |  legge le richieste  | giro del canale      |
      | richieste    |<---------------------| (client R,           |
      | (REDCap)     |  scrive identita'    |  ogni quattro ore)   |
      +--------------+  e i soli esiti      +---+--------------+---+
                                                |              |
                           stato / asserisci /  |              | manda PRIMA
                                  revoca        |              | di scrivere
                                                v              v
      +-------------------------+      +--------------+  +--------------+
      | perimetro               |      | modulo       |  | servizio     |
      | - identita' gestita     |----->| REDCap sulle |  | di posta     |
      | - segreti in Key Vault  |      | istanze      |  +--------------+
      | - due lavorazioni:      |      | servite      |
      |   osservatore (giorno)  |      +------+-------+
      |   canale (4 ore)        |             |
      +----+---------------+----+             | due impronte:
           |               |                  | superficie, indirizzi
           |               | chi e' la        |
           |               | persona, e       |
           |               | creala se manca  |
           |               v                  |
           |        +--------------+          |
           |        | anagrafica   |          |
           |        | (Entra/Graph)|          |
           |        +--------------+          |
           | un record per lavorazione        |
           v                                  |
      +-----------------------------+         |
      | telemetria: due tabelle     |<--------+
      | + regole d'allarme          |
      +-----------------------------+

**La macchina del perimetro ospita due lavorazioni, non una**, ed è il
punto che il diagramma dice per primo. **L’osservatore** gira ogni
giorno, legge lo stato di ogni istanza che ha il modulo e non confronta
niente — non legge il registro e non chiama
[`provisioning_diff()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_diff.md),
e una guardia in `tests/testthat/test-runner-guardie.R` lo sorveglia.
**Il giro del canale** è un job separato, apposta: osservare e agire
hanno cadenze diverse e conseguenze diverse, e un guasto nell’uno non
deve fermare l’altro. Le ragioni della divisione, e perché solo
l’osservatore doveva restare senza confronto, stanno nel §2.

**Dalla 0.20.0 la macchina ne ospita una terza**, il rapporto mensile ai
referenti. Legge il registro e l’anagrafica e manda posta, e basta: non
scrive nel registro, non tocca Entra, e alle istanze chiede una cosa
sola: l’operazione `accounts`, di sola lettura. Dalla 0.26.0 legge
anche, con una chiave che sa solo leggerle, le liste di soppressione del
servizio di posta. Ha la sua unità, la sua tabella e i suoi allarmi, e
sta nel §9.

**La cadenza di quattro ore è una decisione, non un caso.** Dice: chi
compila una richiesta sa entro quattro ore se è formalmente corretta e,
quando la scrittura è accesa, se è stata evasa. Non sono due tempi — il
giro valida e applica nella stessa passata.

**L’ordine dentro un giro, che è la parte da avere in testa.** Il giro
(1) legge il dizionario del registro e si ferma se è derivato da quello
impacchettato; (2) legge le richieste; (3) risolve l’identità di ogni
riga contro l’anagrafica, chiede alle istanze di produzione se REDCap
conosce già i nomi che potrebbe creare (dalla 0.26.0, §4, «Una persona
da creare»), e **crea** l’utenza dove manca; (4) scrive identità e
username nel registro, per una porta che non prende altro; (5) chiede a
ogni istanza il cancello sull’ambito e confronta desiderato e reale per
le sole coppie di cui qualcuno ha chiesto; (6) applica; (7) rilegge; (8)
**manda la posta**, compresa la mail che dice alla persona che ora ha
l’accesso; (9) scrive l’esito, poi il proprietario della riga
(`owned_by`), poi l’account su Entra (`applied_entra_id`, dalla 0.27.0),
poi il sigillo. Le scritture nel registro passano da porte distinte e
restano tali (§4): la prima porta i verbali del verdetto, le altre
l’esito, il proprietario, l’account su Entra e il sigillo.

**«Manda prima, scrivi dopo» è un contratto, non un ordine di comodo.**
Una riga entra nel registro **solo se la sua notizia è partita**: se
l’invio fallisce la riga resta come il registro la porta, e il giro
seguente la ritrova cambiata e riprova. La coda è il registro stesso —
nessun secondo stato, niente da tenere allineato. Il costo accettato in
cambio è che una notifica possa arrivare **due volte**, mai che si
perda.

**La posta del giro va al proprietario della riga.** Il benvenuto e la
mail di accesso vanno alla persona, a `contact_email`; la mail di
accesso di un recapito interno va invece dove l’account riceve la posta
(§4, «La mail di accesso»). Dalla 0.32.0 il referente riceve, al posto
di una mail d’esito per richiesta e di una mail di chiave per persona,
**una mail per giro** con tutte le sue richieste che hanno un esito
nuovo, in tre gruppi
([`mail_round_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_message.md),
§4, «La mail per giro»), e, se nel giro sono nati account dalle sue
righe, **una mail con tutte le chiavi**
([`mail_keys_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_keys_message.md),
§4, «La mail delle chiavi»). Il referente è il **proprietario** della
riga, che il giro legge dal registro degli eventi
([`log_owner()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_owner.md),
§4): il creatore finché la riga non passa a un altro. Non `requested_by`
e non il valore di `owned_by`: dal form `@USERNAME` riempie il primo, ma
il *Data Import Tool* li scrive com’è nel CSV (`requested_by` misurato
il 2026-09-02 e di nuovo il 2026-10-16), e il giro non li riscrive; il
proprietario viaggia in memoria, come per il cancello. Fino alla 0.20.0
un import con il campo vuoto perdeva la chiave
(`POSTA_CREDENZIALE_PERSA`), e uno con un altro indirizzo mandava lì
chiave ed esiti; dalla 0.20.1 la posta andava al creatore, dalla 0.21.0
va al proprietario. Il cancello dell’ambito legge lo stesso
proprietario, ma lo giudica solo quando nessuno ha cambiato la riga;
altrimenti giudica chi ha scritto ciò che il giro esegue.

**Dalla 0.21.0 il ripiego su `requested_by` non c’è più.** Una riga può
cambiare mano, e il ripiego avrebbe scritto a un ex proprietario, la
sola persona che non deve più sentirne parlare. Quando il proprietario
non si stabilisce, le righe vanno in una mail per giro **solo a IT**,
all’indirizzo di `UBEP_POSTA_COPIA`, nessuno in copia, con «Senza
proprietario,» all’inizio dell’oggetto e, nel TL;DR, la frase «Il canale
non ha stabilito il proprietario di queste richieste: questa mail va
solo a IT.» (fino alla 0.31.1 era la frase «referente della riga non
stabilito» in testa a ogni esito). Succede in un giro che non ha un
proprietario da dare: anagrafica non letta, log delle creazioni o log
dei proprietari illeggibile, nessuna riga da giudicare, un log che non
nomina la riga, una scrittura di `owned_by` senza autore sopra quella
del canale (§4). La chiave non va a nessuno che non sia il proprietario
stabilito: una riga il cui proprietario il log non nomina si ferma su
`TRASPORTO_AUTORE_NON_LEGGIBILE` e nessuno nasce. Per la stessa ragione,
con la posta accesa `UBEP_POSTA_COPIA` è obbligatoria (§8): senza IT in
copia la mail per giro di quelle righe non parte.

**Il benvenuto cambia due frasi con la 0.21.0.** La prima non promette
più l’accesso da solo: «Quando l’accesso al progetto sara’ pronto
riceverai un’altra mail, di norma entro quattro ore.», perché quella
mail ora esiste (§4, «La mail di accesso»). Come prima, la frase c’è
solo se l’indirizzo dell’istanza è noto: la promessa riguarda
quell’istanza, e senza indirizzo sarebbe una promessa su un posto che il
messaggio non nomina. La seconda manda le domande al proprietario prima
che a IT: «Per qualunque problema scrivi prima a , che ha chiesto il tuo
account e risponde del tuo primo accesso. Se non riesci a raggiungerlo,
rispondi a questo messaggio: arriva a IT.» Senza proprietario stabilito
il nome non c’è: «Per qualunque problema scrivi prima al referente che
ha chiesto il tuo account, che risponde del tuo primo accesso.» e il
resto uguale. (Le frasi di sopra sono quelle della 0.21.0; dalla 0.32.0
hanno l’accento vero, «Quando l’accesso al progetto sarà pronto ti
arriverà un’altra mail, di norma entro quattro ore.», e la seconda
chiude con «Se non ricevi risposta, rispondi a questa mail: arriva a
IT.».)

**Dalla 0.32.0 benvenuto e accesso alla persona hanno la forma bilingue
nuova**
([`mail_frame()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_frame.md),
la stessa delle mail al referente): saluto «Ciao // Hi (English below)»
col nome di battesimo quando c’è, TL;DR (solo il benvenuto: la mail di
accesso non ce l’ha), corpo italiano, inglese fra
`=== ENGLISH START ===` e `=== ENGLISH END ===`, e chiusura «Ciao,
cheers,» con la firma «REDCap di UBEP, messaggio automatico // UBEP
REDCap, automatic message». Gli oggetti sono «\[REDCap\] Il tuo account
UBEP // Your UBEP account: » per il benvenuto e «\[REDCap\] Hai accesso
al progetto su // You have access to project on » per l’accesso; il
prefisso «\[REDCap\] » apre l’oggetto di tutte le mail del canale,
rapporto compreso. Gli allegati, la data del primo accesso, i contatti e
il fatto che il benvenuto non porta la chiave restano come sopra. Un
accesso che la persona non può ricevere (l’account non ha casella di
posta né indirizzo esterno) non è più una mail a parte al proprietario o
a IT: è una riga del gruppo «Serve un tuo intervento» della mail per
giro.

**Dalla 0.22.0 il benvenuto e la chiave dicono entro quando entrare.**
Una chiave consegnata vale almeno 60 giorni dalla creazione dell’account
o dall’ultimo reset di IT, e un account in cui nessuno entra prima o poi
viene disattivato, mai cancellato. Il benvenuto dice «Primo accesso
entro il .», che dopo quella data la chiave non vale più, che senza
primo accesso l’account viene disattivato, e come farlo riattivare:
prima il referente, poi una risposta al benvenuto, che arriva a IT. La
mail delle chiavi (dalla 0.32.0; prima una mail della chiave per
persona) chiede al referente di consegnare ogni chiave subito, entro la
stessa data, e di rispondere al messaggio per averne una nuova,
togliendo dalla risposta le chiavi citate. La data è il giorno in cui
l’account è nato, nel calendario di Roma, più 59 giorni, scritta
`AAAA-MM-GG` come ogni altra data dei messaggi
([`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md)).
Conta dalla nascita dell’account e non dal giro:
[`directory_create_user()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_create_user.md)
restituisce `created_at`, il `createdDateTime` della risposta di Graph
quando c’è, altrimenti l’istante letto subito prima che la richiesta
parta, che semmai anticipa la data: la posticipa di un giorno solo a
cavallo della mezzanotte, con l’orologio della macchina in anticipo su
quello di Graph, un caso accettato. Un `createdDateTime` che non si
legge, o che non finisce con `Z`, prende lo stesso ripiego. Se la
risposta di Graph lo porti si vedrà alla prima creazione vera.

**Dalla 0.28.0 la chiave arriva al referente con un testo pronto per la
persona**
([`mail_credential_ready_text()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_credential_ready_text.md)),
allora nella mail della chiave, una per persona, dalla 0.32.0 nella mail
delle chiavi; proposto dalla coordinatrice dei referenti il 2026-11-19:
con i passi scritti entra al primo colpo chi con il solo benvenuto non
ci riesce. Il testo sta fra due righe di trattini («INIZIO DEL TESTO DA
COPIARE», «FINE DEL TESTO DA COPIARE»; in inglese «START OF THE TEXT TO
COPY», «END OF THE TEXT TO COPY»), perché nella stessa mail ci sono
anche le istruzioni al referente e il nome utente, che il testo non deve
portare. Dalla 0.32.0 la mail è una per proprietario e per giro, con le
chiavi di tutti gli account nati: fino a tre persone ha il testo già
compilato per ciascuna, da quattro in su il testo una sola volta con i
segnaposto `<<NOME>>` e `<<CHIAVE>>` (in inglese `<<NAME>>` e `<<KEY>>`)
e sotto l’elenco, una persona per riga (§4, «La mail delle chiavi»). Il
testo porta il nome di battesimo della persona, la chiave, la data del
primo accesso se c’è, e otto passi presi dalla WI del primo accesso:
finestra privata sempre, secondo fattore con Microsoft Authenticator per
*Verified IDs* e *Scan QR code* (fino alla 0.30.1 il passo 4 diceva
«solo»; dalla 0.30.2 l’app è un’istruzione e non un vincolo, perché dal
2026-11-25 Entra accetta anche passkey e token OATH software), poi un
indirizzo mail della persona confermato con un codice, che il reset
self-service chiede accanto ad Authenticator al posto del telefono
(deciso il 2026-11-24 con la configurazione di Entra), *Yes* a *Stay
signed in?*, e in *My Projects* il progetto, o la mail di accesso da
aspettare se non c’è ancora. Non porta l’indirizzo dell’istanza, il
progetto né il nome utente: chiave e contesto non viaggiano insieme,
deciso il 2026-11-19. Il testo dice che nome utente e indirizzo stanno
nel benvenuto, e la frase che lo introduce chiede al referente di non
aggiungerli. La frase sulla consegna non dice più «una mail nuova con la
sola chiave» ma «con il testo pronto qui sotto, che porta la chiave
senza il nome utente». Dalla 0.30.2 il passo 5 dice anche che cosa fare
se il codice per l’indirizzo di recupero non arriva.

**Dalla 0.31.0 il benvenuto porta in allegato la WI del primo accesso**
(UBEP-WI_004b, versione 01.00, dalla 0.32.1 la 01.01), in italiano e in
inglese, come PDF. Un link alla cartella condivisa scade (i link
«Chiunque» durano al più 180 giorni dal 2026-12-10) e chiede un account
a chi non ne ha ancora uno; un allegato non scade e non chiede niente.
Il testo dice, in una frase per lingua e fuori dai passi (restano tre),
che le istruzioni sono in allegato. I due file stanno nel pacchetto, in
`inst/extdata/benvenuto/`, con i nomi della resa, e arrivano alla
persona con i nomi di
[`mail_welcome_attachments()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments.md):
«Istruzioni primo accesso REDCap (UBEP-WI_004b 01.01).pdf» e «REDCap
first access instructions (UBEP-WI_004b 01.01).pdf». Quella funzione
fissa anche il tipo e lo sha256 di ciascuno: l’approvato sta nel codice,
non nella cartella. Gli allegati vanno solo con il benvenuto (anche con
la posta dirottata):
[`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
li passa al `mailer` come argomento `attachments`, e le altre mail lo
lasciano fuori;
[`mail_send()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_send.md)
li legge in binario e li manda in base64, e senza allegati il corpo per
il servizio di posta è identico a quello di prima.

**All’avvio il giro verifica gli allegati, e senza non parte.** Con la
posta accesa, `dev/runner-canale.R` chiama
[`mail_welcome_attachments_check()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments_check.md)
prima di leggere qualunque segreto, di creare qualunque account e di
scrivere il record: i due file devono esserci nel pacchetto installato e
avere lo sha256 approvato. Se no il giro si ferma con un errore che
nomina il file mancante o diverso. È voluto: un benvenuto perso non si
ritenta, e un account nato senza le istruzioni costa più di un giro
saltato, che si vede perché l’allarme `ubep-canale-assenza` suona. Un
file guasto nell’installazione (un pacchetto costruito da una copia
senza `inst/extdata/benvenuto/`, o con i PDF cambiati da un filtro di
fine riga) lo mostra il primo giro. La verifica si ripete dentro il
giro, prima della prima creazione, insieme al controllo che il `mailer`
prenda `attachments`: se non passa, il giro non crea nessuno e lo dice
con `TRASPORTO_CREAZIONE_SENZA_POSTA`. Un file che sparisce o diventa
illeggibile dopo quel punto (un pacchetto reinstallato mentre il giro
gira) perde il benvenuto di chi nasce da lì in poi, come ogni benvenuto
non partito: `POSTA_BENVENUTO_PERSO` e `benvenuti_persi`, con il nome
del file nel journal («Il benvenuto non e’ partito: allegato non
trovato: …»). La chiave parte lo stesso, e il giro finisce e scrive il
suo record.

**Come si cambia la WI allegata.** Un’altra versione è un’altra
approvazione, e si fa in un rilascio:

1.  la resa della WI in PDF (non si rilancia la resa per
    «ricontrollare»: ogni resa produce un file con uno sha256 diverso),
    con il codice e la versione nuovi nel nome;
2.  i file nuovi in `inst/extdata/benvenuto/` al posto dei vecchi;
3.  in
    [`mail_welcome_attachments()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments.md)
    il nome del file, il nome nella mail e lo sha256; nello stesso
    commit, in `tests/testthat/test-provisioning-mail.R`, la tabella
    `allegati_approvati`, che ripete questi valori per conto suo: il
    test fallisce finché i due posti non coincidono con i file;
4.  la versione in `DESCRIPTION`, la voce in `NEWS.md` e il rilascio
    come ogni altro (§9, «La forma del rilascio»).

**La posta è spenta di default**, e la ragione non è intuitiva: con
«manda prima, scrivi dopo» una posta semplicemente spenta bloccherebbe
*ogni* scrittura nel registro. Quindi senza la variabile che la accende
il giro fa esattamente quello che faceva prima che la posta esistesse —
calcola, scrive, non manda — così installare il pacchetto non fa partire
nessun messaggio al timer successivo.

**Che cosa garantisce una simulazione, e che cosa no.** Un giro simulato
non scrive né sulle istanze né in ambito, ma **riporta l’esito nel
registro**: è `simulated`, con `applied_as` che dice che cosa
succederebbe. Fino alla versione 0.10.0 del modulo quel «che cosa
succederebbe» era l’eco della richiesta e non un piano verificato: il
modulo risolveva il nome di un ruolo e quello di un gruppo solo dentro
il ramo che scrive, quindi una richiesta che nominava un ruolo
inesistente usciva `creato` in simulazione e sarebbe stata rifiutata da
una scrittura vera. Dalla versione successiva le due risoluzioni girano
su ogni giro — sono letture — e una simulazione rifiuta ciò che
rifiuterebbe una scrittura. **Resta fuori dalla garanzia l’esistenza
dell’utente sull’istanza**: nessun punto del modulo verifica che uno
username esista lì, e REDCap accetta diritti per un login che non c’è,
ed è così che nascono le righe orfane. Su un’istanza che non abbia
ancora la versione nuova, un `simulated` va letto come «nessun ostacolo
di forma», non come «funzionerà».

## 2. I due cancelli, e che cosa fa scattare ciascuno

Il canale non decide di scrivere in un posto solo. Due cancelli
indipendenti stanno fra una richiesta e una scrittura, e rispondono a
due domande diverse.

### Il soffitto di major

Il primo cancello confronta le versioni, ed è l’unico punto del codice
che lo fa. La finestra è espressa in **major interi**, non in versioni
complete: due versioni dentro lo stesso major non hanno bisogno di
essere ordinate, il che toglie di mezzo la trappola dell’ordinamento
lessicografico.

Tre regimi:

| Regime | Quando | Effetto |
|----|----|----|
| sotto il pavimento | major minore del minimo | il canale rifiuta ogni operazione |
| collaudata | dentro la finestra | operazione ordinaria |
| sopra il soffitto | major maggiore del massimo | la scrittura è forzata a simulazione |

**Il major è una dichiarazione di politica, non una garanzia di
compatibilità.** Dice quali versioni scegliamo di sostenere e su quali
proviamo, e questo è tutto ciò che dice. La compatibilità la controlla
l’altro cancello, e la misura sul parco lo mostra: la superficie da cui
il canale dipende cambia *dentro* un major e resta identica attraverso
tre major consecutivi.

### La stretta di mano sull’impronta

Il secondo cancello confronta le **superfici**. Il modulo calcola
l’impronta della superficie che il canale usa — le firme di sei metodi e
la mappa dei privilegi — e la riporta a ogni risposta. Il client
dichiara, quando chiede di scrivere, l’elenco delle impronte contro cui
è stato collaudato. Il modulo concede la scrittura solo se la propria
impronta è in quell’elenco.

[`check_fingerprint()`](https://ubesp-dctv.github.io/ubep.azure/reference/check_fingerprint.md)
**declassa soltanto**: può portare un’istanza da collaudata a non
collaudata, mai il contrario. La direzione unica è la proprietà che
rende il meccanismo sicuro da estendere.

> Un’impronta ignota non è un guasto: è una versione che aspetta di
> essere collaudata. Il declassamento è il modo in cui il sistema
> **chiede di essere ricollaudato** invece di scrivere alla cieca.

Anche una risposta senza impronta, o con un’impronta di forma sbagliata,
declassa. La forma si controlla prima del confronto e mai dopo, perché
un elemento JSON che arriva come lista di uno invece che come scalare
verrebbe altrimenti confrontato — e potrebbe combaciare — dove sta un
valore singolo.

### Misurate e certificate non sono la stessa cosa

Il registro delle superfici, un file CSV impacchettato, porta due
colonne che si somigliano e non vanno confuse.

- [`tested_fingerprints()`](https://ubesp-dctv.github.io/ubep.azure/reference/tested_fingerprints.md)
  restituisce le impronte **misurate**: qualcuno ha letto lo stato di
  quell’istanza e ha registrato che cosa ha visto.
- [`certified_fingerprints()`](https://ubesp-dctv.github.io/ubep.azure/reference/certified_fingerprints.md)
  restituisce le sole impronte con una **data di conformità**: su quella
  superficie una run di conformità ha scritto per davvero, riletto, e
  visto che il risultato era quello asserito.

Il chiamante ordinario dichiara le certificate. La run di conformità
dichiara le misurate, e deve: la superficie che sta per certificare non
ha una data per definizione, e pretenderla ricreerebbe la trappola
d’ordine — il cancello forzerebbe la simulazione, la run non potrebbe
scrivere, e la data non potrebbe essere guadagnata mai. Una riga
aggiunta da una semplice lettura di stato **misura** una superficie, non
certifica che cosa succede a scriverci.

### Due punti ciechi, dichiarati

**L’impronta misura dichiarazioni, non comportamenti.** Un cambiamento
nel *corpo* di uno dei sei metodi, a firma invariata, resta invisibile.
È per costruzione, non per difetto: la conferma che il lettore legge non
allarga ciò che guarda.

**L’impronta ha un ingresso che non è la versione di REDCap.** La mappa
dei privilegi può guadagnare un campo in base a un’impostazione
dell’istanza, fuori dal blocco condizionato dal progetto. Se
quell’impostazione venisse accesa, l’impronta cambierebbe senza alcun
aggiornamento di REDCap: le scritture si degraderebbero a simulazione e
si andrebbe a cercare un cambio di versione che non c’è stato. È un
rischio di diagnosi, non di sicurezza, ed è scritto qui perché costa
mezza giornata a chi non lo sa.

### Il confronto fra desiderato e reale: spento nell’osservatore, acceso nel giro

[`provisioning_diff()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_diff.md)
esiste, è collaudato, ed è la parte del canale che decide che cosa
succede. **L’osservatore non lo chiama, e non deve.**

La ragione è di ordine, non di qualità. Il registro dichiara il
desiderato, e l’osservatore legge lo stato di un’istanza **per intero**
— nessuno gli chiede coppie specifiche, è la sola passata che esiste
finché non c’è un registro da cui ricavarne una stretta
(`dev/runner-osservatore.R` lo dice con queste parole). Un confronto
fatto lì, fra il desiderato dichiarato dal registro e quel reale letto
per intero, classificherebbe **ogni coppia esistente** come non più
voluta, ogni volta che il registro non nomina ancora quella coppia — e
all’inizio della migrazione del parco non ne nomina quasi nessuna. Non è
la chiamata che scrive a essere pericolosa: è il confronto che la
alimenterebbe. Per questo l’osservatore non lo calcola affatto, invece
di calcolarlo e non usarlo — e un controllo in
`tests/testthat/test-runner-guardie.R` sorveglia che quel job resti
così.

**Il giro del canale lo chiama, e può fin da subito.** La differenza non
è che il registro sia più popolato oggi di quanto lo sarebbe stato ieri:
è che il giro non legge mai lo stato di un’istanza per intero. Chiede al
modulo le sole coppie che il registro nomina — quelle desiderate e
quelle da revocare, più quelle su cui il cancello sull’ambito deve
interrogare — e confronta il reale con il desiderato solo su quelle. Un
registro vuoto o appena iniziato non produce righe in più da
confrontare: produce meno domande da fare, e zero righe è un risultato
quieto, non un falso «tutto revocato». Non c’è quindi un interruttore da
aspettare: la sicurezza non viene dal registro essere pieno, viene dal
confronto non guardare mai più di quanto qualcuno ha chiesto — una
proprietà del codice, non una soglia di avanzamento della migrazione.

**Questo non riguarda la scrittura**, che resta un interruttore separato
e distinto dal confronto: il giro simula di default, e scrive solo
quando la scrittura è richiesta esplicitamente (§1). Il confronto sempre
acceso dice solo che cosa cambierebbe; se scriverlo per davvero è una
decisione ulteriore, presa altrove.

## 3. Il protocollo di riqualificazione

Un aggiornamento di REDCap che cambia la superficie è **procedura
ordinaria**, non caso eccezionale. Da qui in avanti il parco si
aggiorna, e ogni aggiornamento che tocca la superficie chiede questi
quattro passi, in quest’ordine.

1.  **Leggere l’impronta corrente** dall’istanza, con una lettura di
    stato.
2.  **Aggiungere la riga** al registro delle superfici, con la data di
    oggi e la conformità vuota. Le righe vecchie non si toccano:
    certificano le superfici che le istanze non ancora aggiornate
    espongono ancora.
3.  **Eseguire la conformità**, che può scrivere perché dichiara le
    impronte misurate e non quelle certificate.
4.  **La run scrive lei la data.** Non si digita a mano: un innesco che
    dipende da qualcuno che si ricorda di scrivere una data è un
    promemoria, ed è proprio la cosa che il meccanismo esiste per
    sostituire.

Fra il passo 1 e il passo 4 il chiamante ordinario continua a leggere, e
le sue scritture sono degradate a simulazione. È il comportamento
voluto.

`dev/riqualifica-superficie.R` esegue i quattro passi nell’ordine, e ha
un modo `--diagnosi` che dice solo dove siamo senza scrivere niente.
Esiste come script invece che come procedura da rifare a mano perché il
momento in cui serve è subito dopo una finestra di manutenzione, che è
il momento peggiore per improvvisare quattro passi in ordine.

**Il vincolo d’ordine fra i due cancelli.** Se l’istanza è *sopra il
soffitto* di major, la scrittura è forzata a simulazione e i cinque casi
della conformità escono rossi per una ragione che non è una difformità.
Va alzato prima il soffitto nel modulo e ridistribuito il modulo, e solo
dopo rieseguita la conformità. Mai il contrario. Per un aggiornamento
dentro lo stesso major questo ramo non scatta, ed è il caso ordinario.

**Due precondizioni che lo script non può verificare da solo**, e che
vanno controllate prima:

- l’account di prova non deve avere diritti nel progetto di conformità.
  Il passo di revoca non ripristina niente: toglie i diritti, e questo
  coincide con lo stato iniziale solo se quello stato era vuoto;
- il progetto di conformità deve già definire i ruoli e il gruppo di
  accesso che i casi nominano. Il canale asserisce le appartenenze e non
  le crea, e un ruolo mancante torna come errore di dato su un caso —
  che **somiglia** a una difformità e non lo è.

Il progetto di conformità dev’essere un progetto destinato a durare. Il
primo non lo era: nato da uno spike, marcato come cancellato quando lo
spike è stato smontato, avrebbe continuato a funzionare per tutto il
conto alla rovescia di REDCap e poi sarebbe stato ripulito. Un progetto
di conformità marcato per la cancellazione fallisce nel modo peggiore:
non adesso, ma alla prima run dopo un cambio di versione — cioè la run
il cui fallimento verrebbe letto come «la versione nuova rompe il
canale».

## 4. Il registro delle richieste

### Lo schema è un file, non del codice

Il dizionario del registro vive come CSV impacchettato, e REDCap lo
importa com’è: **un artefatto, due consumatori**. I nomi dei campi del
registro sono anche i nomi dei campi della richiesta, quindi fra i due
non c’è nessuna mappa e nessuna chiave può cadere in un valore di
riserva senza che qualcuno se ne accorga. È l’intera ragione per cui
quei nomi sono stati scelti così.

### Chi scrive che cosa

Il referente compila la richiesta. I campi d’esito li scrive la
lavorazione, e sul form portano `@READONLY`: la marca governa il
**form**, non l’API, quindi la lavorazione continua a scriverli mentre
chi compila non può. Senza quella marca un referente potrebbe digitare
«applicata» nel campo d’esito, e il registro porterebbe un successo che
nessuno ha prodotto.

**`owned_by` lo scrive solo il canale, e il suo valore non si crede.**
Dice di chi è la riga, e sul form si vede (`@READONLY`, etichetta *Row
owner*) perché il referente sappia di chi è la riga senza chiederlo. Ma
la marca governa il form, non l’API, e il *Data Import Tool* è aperto ai
referenti: chiunque può importare un valore in `owned_by`, come in
`requested_by`. Il proprietario è quindi il valore dell’**ultima
scrittura di `owned_by` fatta dall’account del canale** (quale account
sia lo dice il paragrafo «L’utenza del canale si configura», più sotto
in questa sezione), letta nel registro degli eventi
([`log_owner()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_owner.md)),
oppure il creatore
([`log_creators()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_creators.md))
se il canale non ne ha mai scritta una. Il campo vuoto, come nelle righe
di prima della 0.21.0, vuol dire «di chi l’ha creata». Si crede al log e
non ai campi, per la ragione per cui oggi si crede al log per il
creatore.

Il proprietario si legge con **una sola chiamata per giro**,
`logtype = "record"`, senza finestra di tempo: un passaggio può essere
più vecchio di qualunque finestra, e la riga tornerebbe al suo creatore.
Il costo è che quel log contiene creazioni, modifiche e cancellazioni di
tutto il registro, e **cresce con il traffico**: più richieste, più
modifiche, più risposta a ogni giro. Si chiede se una riga è da
giudicare, è cambiata dopo l’applicazione o porta un sigillo (dalla
0.27.0: serve all’`id` dell’account su Entra), e solo dopo il log delle
creazioni, da cui il proprietario ripiega; in pratica a ogni giro.

**`applied_entra_id` lo scrive solo il canale, e il suo valore non si
crede**, dalla 0.27.0. Dice a quale account su Entra il canale ha dato
l’accesso, e sul form si vede (`@READONLY`, etichetta *Entra account
applied*, visibile quando è pieno). Come per `owned_by`, la marca
governa il form e non l’API: un valore importato da un referente non
vale. Vale l’ultima scrittura del campo fatta dall’account del canale,
letta nel registro degli eventi
([`log_channel_entra_id()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_entra_id.md)),
nella forma della sua porta, `applied_entra_id = '<valore>'` e
nient’altro. Sta fuori dal sigillo: scriverlo non muove il sigillo, e il
dizionario che torna indietro toglie il valore dalle righe ma non dal
registro degli eventi, dove il canale lo ritrova.

### Il giro scrive da cinque porte, e restano separate

La prima porta deposita **identità e username** appena la risoluzione è
fatta, e non prende altro. La seconda deposita **l’esito**, e avviene
dopo l’invio della notifica. In mezzo c’è la posta. La terza deposita
**il proprietario**, `owned_by`
([`register_owner_import()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_owner_import.md),
che non prende altro campo). La quarta deposita **l’account su Entra**,
`applied_entra_id`
([`register_entra_id_import()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_entra_id_import.md),
che non prende altro campo; dalla 0.27.0). La quinta deposita **il
sigillo**, per ultima.

**`owned_by` va prima del sigillo, e l’ordine è ciò che regge il
meccanismo.** Il proprietario di un tratto della vita della riga si
legge sotto il sigillo che lo apre: l’approvazione e le modifiche di
quel tratto si giudicano con chi era proprietario allora. Se `owned_by`
stesse sopra il sigillo dello stesso giro, il tratto che segue vedrebbe
ancora il vecchio proprietario. Il campo si scrive ogni volta che il
proprietario è stabilito e il campo dice altro: alla prima esecuzione
(il creatore), a tutte le righe di prima della 0.21.0 al primo giro dopo
il rilascio, a ogni passaggio. Si scrive anche in un giro simulato, come
l’identità, dove nessuno passa. Un passaggio non scritto si perde: il
giro dopo legge dal log il vecchio proprietario e la riga chiede le
approvazioni a lui. Il corpo rifiutato va negli `errori` del record, ed
è lì che IT lo trova; l’esito è già partito, e il nuovo proprietario ha
già letto che la riga è sua. Per i casi in cui un passaggio o un sigillo
non entra nel log c’è un codice a parte (più sotto, «Quattro codici del
proprietario, del sigillo e dell’account su Entra»). Senza l’account del
canale configurato la porta non viene chiamata.

**L’account su Entra va dopo il proprietario e prima del sigillo.**
L’`id` si scrive alla prima esecuzione, cioè per una riga che il giro
chiude `applied` senza un sigillo del canale prima del giro, ed è l’`id`
del titolare del nome servito nella spazzata; sulle righe già sigillate
lo scrive solo il riempimento (§4, «Una riga eseguita non cambia
coppia»). Un `id` scritto e un sigillo no lasciano una riga mai
eseguita, che il giro dopo trova conforme e sigilla; un sigillo scritto
e un `id` no lasciano una riga sigillata senza `id`, che prende il
riempimento. Un valore che il campo mostra già e che il log non ha si
scrive due volte, vuoto e poi il valore, come `owned_by`: REDCap non
registra una scrittura che lascia il campo com’è. Una scrittura
dell’`id` rifiutata o scaduta, una delle due o l’unica, è
`TRASPORTO_ENTRA_ID_NON_REGISTRATO` negli `errori`. Non in un giro
simulato, né senza l’account del canale o senza il log dei proprietari:
dove nessun valore si crede, la porta non si chiama.

Il sigillo ha una porta sua e non è una colonna dell’esito, e la ragione
è che il corpo dell’esito si scrive a ogni esito: una colonna del
sigillo lì dentro porterebbe un valore ogni volta, e il valore onesto
quando non si è applicato niente è vuoto. Un `data_error` su una riga
già applicata azzererebbe allora il sigillo, togliendo la protezione
proprio alle righe che sono le sole ad averla.

La conseguenza da conoscere quando si tocca il testo dei messaggi: il
frame da cui il giro compone la notifica è il registro **come è stato
letto**, e resta volutamente immobile — è il metro contro cui si misura
che cosa è cambiato. Quindi ciò che il messaggio deve dire e che quel
frame ancora non porta va passato **esplicitamente** a chi compone.
Allargare il frame dell’esito sarebbe la scorciatoia sbagliata: quel
frame è anche il corpo dell’import, e allargarlo farebbe passare
l’identità per la porta dell’esito.

Una richiesta è **una persona su un progetto**. Una coppia che compare
due volte è un errore su **entrambe** le righe, non su una: una delle
due è l’errore e non c’è modo di sapere quale. Indovinare quale vince è
ciò che fa un libro mastro; un registro si rifiuta.

### Una riga cambiata dopo essere stata applicata

REDCap non ha una proprietà per riga: i diritti sono per strumento, e la
sola cosa che partiziona le righe sono i gruppi di accesso, che qui non
ci sono per scelta: nasconderebbero le righe altrui e renderebbero i
doppioni incomprensibili. Chiunque abbia il registro può quindi
modificare la riga di un altro.

Il giro scrive accanto a ogni riga applicata il **sigillo** di ciò che
ha applicato: dodici caratteri sui campi di intento, e su nessun altro.
Un sigillo che al giro dopo non corrisponde significa «modificata dopo
l’applicazione».

**Il sigillo con cui si confronta la riga viene dal log, come il
proprietario** (deciso il 2026-10-17). Con l’utenza del canale
configurata il giro non confronta la riga con il campo `applied_seal`,
ma con l’ultimo `applied_seal` che il canale ha scritto nella vita
attuale della riga, letto dal log dei proprietari che il giro chiede
comunque
([`log_channel_seal()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_seal.md)).
Il campo si scrive per import come ogni altro: chi cambiasse la riga di
un collega importando anche il sigillo della riga cambiata, che è un
hash pubblico, la farebbe sembrare intatta, e la modifica si eseguirebbe
con i diritti del proprietario senza approvazione. Una riga che il
canale non ha mai sigillato è una riga mai eseguita, qualunque cosa
porti il campo. Il campo riprende il sigillo del canale alla prossima
esecuzione della riga; una riga trattenuta lo lascia com’è, perché un
sigillo riscritto lì dal canale finirebbe nel log come un’esecuzione in
più, sopra la modifica per cui la riga è ferma. Senza l’utenza, o quando
il log dei proprietari non si legge, si confronta il campo come prima;
nel secondo caso nessuna riga ha un proprietario, e nessuna si esegue.

**Di chi è una riga, e chi la sblocca.** Una richiesta è del suo
**proprietario**. All’inizio è chi l’ha creata; da quando passa
all’ultimo (deciso il 2026-10-16), è l’autore dell’ultima modifica
approvata ed eseguita, IT compresa: se un account di IT modifica e la
modifica viene approvata ed eseguita, la riga passa a IT. Approvare la
modifica di un collega vuol dire cedergli la riga. La regola per le
modifiche altrui, decisa il 2026-10-14 per il creatore, vale ora per il
proprietario:

- se la modifica l’ha fatta **solo il proprietario**, il giro la esegue
  come qualunque altra riga e la risigilla, senza chiedere niente a
  nessuno;
- se nella modifica ha messo mano **qualcun altro**, la riga prende
  l’esito `held` e si ferma dove si ferma una revocata, prima che il
  piano si formi, quindi **nessuna istanza viene interrogata**. Resta
  ferma finché il proprietario non incolla il sigillo corrente in
  `approved_seal`; l’approvazione di chiunque altro, compreso chi ha
  fatto la modifica, non vale. Una modifica successiva del proprietario
  non sblocca la riga: non dice che ha visto quella dell’altro, e
  l’approvazione è l’atto che lo dice.

**La riga passa all’ultimo.** Lo decide il giro che esegue, una volta,
dopo che il cancello ha lasciato passare la modifica
([`log_next_owner()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_next_owner.md)):
la riga passa al più recente fra gli autori che contano di quella
esecuzione. Passa tutta: il cancello sui diritti, l’approvazione delle
modifiche future, esito e chiave, il rapporto mensile. Ogni modifica
approvata ed eseguita fa passare la riga, anche la sola correzione di un
indirizzo. Non c’è una mail apposita: la riga dell’esecuzione che
trasferisce, nella mail per giro del nuovo proprietario (IT in copia),
dice «Da ora la richiesta è tua: le modifiche di altri referenti
aspettano la tua approvazione, oppure quella di IT». Il vecchio
proprietario lo sa perché ha approvato; se ha approvato IT al suo posto,
di solito il vecchio non c’è più. Nessuna riga si cancella, in nessun
caso: «cancella e ricrea» non è una via per cambiare proprietario.

**La revoca non sposta la riga, libera o approvata.** Si giudica l’atto
e non il percorso: chi ha scritto solo `request_status = revoked` non
diventa proprietario, anche quando il proprietario ha approvato la
revoca, e anche quando la versione eseguita porta pure la modifica di un
altro. In quel caso la riga passa al più recente fra gli altri autori
che contano, e resta al proprietario quando restano solo revoche. Così
il proprietario che approva per scrupolo una revoca conserva la
possibilità di riattivare da solo. Una modifica scoperta (più sotto) non
è mai una revoca, qualunque cosa il suo autore abbia scritto dopo.

**Più autori dall’ultima esecuzione: contano le scritture rimaste nella
riga** (scelta fra tre il 2026-10-17). Per ogni campo di intento il cui
valore attuale differisce da quello eseguito, l’autore che conta è chi
l’ha scritto per ultimo; una scrittura poi sovrascritta non conta, e un
campo riportato al valore eseguito non è una modifica. In una riga mai
eseguita non c’è un valore con cui confrontare e conta ogni campo
scritto, anche se poi svuotato, perché un campo vuoto decide che cosa si
concede (un accesso senza gruppo, senza scadenza). Il cancello giudica i
diritti di **tutti** questi autori, e il proprietario nuovo è il più
recente di loro. La regola di fondo è quella di sempre: chi ha scritto
ciò che si esegue ha *Full Access* e potrebbe farlo a mano. I diritti di
chi approva non si controllano, perché approvare non è scrivere e non
aggiunge potere alla modifica; è il caso per cui serve il passaggio, un
proprietario che ha perso i diritti e cede la riga.

**La via d’uscita da una scrittura di chi non ha diritti.** Il
proprietario riscrive quel campo, e l’altro smette di esserne l’autore.
Va **cambiato il valore e poi rimesso**: REDCap non registra una
scrittura che non cambia il valore, quindi riscrivere lo stesso valore
lascerebbe l’altro come autore. **I due salvataggi vanno fatti uno dopo
l’altro, lontano dal giro.** Fra il primo e il secondo il registro porta
il valore provvisorio, e un giro del canale (ogni quattro ore) che parta
in mezzo lo legge e può eseguirlo: chi cambia e rimette deve salvare di
seguito, e non avviare la procedura a ridosso di un giro. Senza questa
via, una riga toccata per errore da un referente senza diritti e mai
eseguita resterebbe ferma per sempre, perché non si cancella niente.
Vale anche per una scrittura fatta sotto il sigillo mentre un giro
girava (più sotto, il tratto scoperto).

**Anche prima dell’esecuzione.** Una riga che il giro non ha ancora
applicato, appena depositata o rimasta in coda per un errore di
trasporto o un dato da correggere, non ha un sigillo da confrontare, ma
è del suo proprietario lo stesso: cambiata da un altro, il giro la
eseguirebbe senza chiedere niente a chi ne risponde. Per questo il giro
legge il log anche di ogni riga non ancora applicata su cui potrebbe
agire (il cancello dell’identità l’ha lasciata passare, o aspetta di
essere creata, e il proprietario è noto), e la regola è la stessa.
Cambia una cosa sola: su una riga sigillata è il sigillo a dire che la
riga è cambiata, quindi un log che non nomina nessuno la ferma; su una
riga mai applicata un log che non nomina nessuno dice che nessuno l’ha
cambiata. Il costo è una chiamata per ogni riga in coda, a ogni giro in
cui resta in coda. Riportare i campi ai valori di prima non sblocca una
riga mai applicata, perché la modifica dell’altro resta nel log: arriva
il sigillo della versione ripristinata, e il proprietario lo incolla.

Il proprietario si legge dal registro degli eventi, come il creatore da
cui parte
([`log_creators()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_creators.md),
con `logtype = "record_add"`, non `requested_by`): è l’utenza che il
cancello dell’ambito giudica quando nessuno ha cambiato la riga. Chi
approva non ha bisogno di un controllo dei diritti suo, per la ragione
detta sopra: il cancello giudica gli autori che contano, non chi
approva.

**IT approva come il proprietario**, deciso il 2026-10-15. Le utenze
elencate in `UBEP_APPROVATORI_IT` sulla macchina (nomi utente REDCap
separati da virgole) stanno dove sta il proprietario, alle stesse tre
condizioni. Serve alla richiesta il cui proprietario ha lasciato UBEP:
non resta ferma per sempre, e non bisogna cancellare la riga e perdere
chi l’aveva depositata. L’elenco non sta nel repository, che è pubblico;
senza la variabile approva solo il proprietario. Si confronta senza
badare alle maiuscole, perché è scritto a mano sulla macchina, e
un’approvazione di IT copre anche, sotto l’esecuzione che ha prodotto,
la modifica che ha approvato, come quella del proprietario. Un limite da
sapere: il cancello dell’ambito giudica gli autori che contano, e il
proprietario solo quando nessuno ha cambiato la riga. Una riga lasciata
com’è da un proprietario che non gestisce più il progetto si ferma al
cancello a ogni giro, anche con IT che approva; la modifica di un
referente che ha i diritti, approvata da IT, passa, e fa passare la riga
a lui.

La regola sta in un punto solo,
[`change_needs_approval()`](https://ubesp-dctv.github.io/ubep.azure/reference/change_needs_approval.md),
e ha **una sola eccezione: la revoca**, decisa il 2026-10-15. La revoca
della richiesta di un altro non aspetta il proprietario quando chiunque
altro vi abbia messo mano ha *User Rights* con *Full Access* sul
progetto: togliere un accesso non concede niente, e chi gestisce gli
utenti del progetto potrebbe farlo a mano, che è la stessa regola del
cancello. «Revoca» vuol dire poco, di proposito
([`log_revocation_only()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_revocation_only.md)):
la riga ora chiede `revoked`, e ciò che gli altri hanno scritto è quello
e nient’altro. Una revoca che sposta anche il ruolo, la persona o il
progetto è una modifica come le altre. E vale solo per una riga con una
persona a cui togliere l’accesso: una riga revocata la cui persona il
tenant non ha più si chiude prima di interrogare le istanze, nessuno ne
leggerebbe i diritti, e aspetta il proprietario come prima.

I diritti li dice l’istanza, e il giro li ha solo dopo averla
interrogata. Quindi una revoca di un altro non si ferma prima del piano
come le altre righe trattenute: resta in sospeso fino al cancello, che
chiede i diritti di tutti quelli che l’hanno toccata
([`scope_withdrawal()`](https://ubesp-dctv.github.io/ubep.azure/reference/scope_withdrawal.md)).
Se li hanno, la revoca va avanti e i diritti del proprietario non
contano, a meno che non abbia messo mano anche lui; se a uno manca, la
riga torna alla regola comune e prende `held`, con lo stesso messaggio;
se un permesso non si legge, prende `TRASPORTO_PERMESSO_NON_LEGGIBILE`
come sul cancello ordinario.

**Chi ha cambiato la riga.** Il giro legge il registro degli eventi
della sola riga, tutta la sua storia, con una chiamata per riga cambiata
o non ancora applicata: nessuna nella notte ordinaria. Contano le
scritture dei campi di intento dopo l’ultima scrittura di `applied_seal`
del canale, che è il segno dell’ultima esecuzione (con l’utenza
configurata un sigillo importato da un altro account non è
un’esecuzione,
[`log_executions()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_executions.md):
ruolo e sigillo nello stesso evento restano una modifica di chi li ha
scritti), e solo quelle ancora presenti nella riga (sopra); ciò che
viene prima era già stato eseguito. Se quella scrittura non è più nel
log conta tutta la storia, che può solo far chiedere un’approvazione più
spesso.

«Già eseguito» vale per ciò che il giro ha letto, e il giro scrive il
sigillo per ultimo: una modifica fatta mentre il giro interroga il
tenant e le istanze finisce sotto il sigillo senza essere stata
eseguita, e passerebbe per del proprietario alla sua prossima modifica.
Per questo il giro rilegge anche il tratto fra l’ultima esecuzione e
quella prima
([`log_uncovered_authors()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_uncovered_authors.md)):
una modifica di un altro che sta lì conta, a meno che sopra di lei,
nello stesso tratto, ci sia l’approvazione del proprietario con il
sigillo che quell’esecuzione ha scritto. **Ogni tratto si giudica con il
proprietario di allora**: quello che il log dà sotto il sigillo che apre
il tratto
([`log_owner()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_owner.md)),
cioè l’ultima scrittura di `owned_by` del canale precedente al tratto,
oppure il creatore. Dopo un passaggio, giudicato con il proprietario di
oggi, il tratto vedrebbe l’approvazione del vecchio proprietario come
quella di un estraneo, e la riga tornerebbe trattenuta senza nessuna
modifica nuova. Una scrittura sopra quell’approvazione conta anche
quando è del proprietario di allora che oggi non lo è più: chi cede la
riga e scrive mentre il giro la passa non è il nuovo proprietario, e
nessun altro la nominerebbe. Leggere i valori che il canale ha scritto
nel tempo è ammesso; ciò che non si fa è ricalcolare a posteriori
decisioni già prese e registrate (autori, approvazioni, revoche).

**Anche nel tratto contano solo le scritture rimaste nella riga**
(deciso il 2026-10-17, dalla revisione finale): una scrittura scoperta
conta per i campi di cui è ancora l’ultima scrittura non del canale
nella vita attuale della riga, e smette di contare quando qualcuno, che
non sia il canale, li riscrive. Contata per intero, una scrittura di chi
non ha diritti fermava la riga per sempre: il proprietario che cambia il
campo e lo rimette riporta la riga al sigillo, il giro la trova intatta
e non la risigilla, il tratto non si sposta, e a ogni modifica
successiva del proprietario, revoca compresa, il cancello avrebbe
chiesto i diritti di quell’altro. Il valore che una scrittura scoperta
ha lasciato sotto il sigillo non è quello eseguito, e il giro lo tratta
come ignoto: chi lo riscrive sopra il sigillo, dopo averlo cambiato, è
l’autore della modifica, e non passa per chi ha riportato il campo al
valore eseguito.

Basta un tratto: una modifica scoperta ferma la riga, una riga ferma non
scrive sigilli, e il confine non si sposta finché il proprietario non
approva. Riscrivere il campo non lo sposta: toglie la modifica dalla
riga, e una riga tornata al sigillo non si risigilla. Copre anche
l’approvazione di IT, e una revoca sola non è mai scoperta: non concede
niente, e contata farebbe approvare al proprietario la riattivazione
della propria richiesta dopo una revoca libera di chi gestisce il
progetto.

Il campo dell’approvazione e lo stato del sigillo si vedono nel modulo
quando la riga porta un sigillo **o** ha l’esito `held`. Una riga mai
eseguita può essere trattenuta, e non ha sigillo: mostrato solo accanto
a un sigillo, il campo dove incollare l’approvazione sarebbe nascosto
proprio lì.

Le scritture del canale non contano. Il giro riscrive lo `username` che
risolve prima di leggere il log, e `username` è un campo di intento:
contata, quella scrittura farebbe del canale l’autore di ogni modifica,
e di chiunque altro il suo approvatore. Il canale si riconosce **per
utenza e non per evento**: REDCap registra solo i campi che un import ha
cambiato, quindi la riscrittura dello `username` arriva da sola, senza
niente nell’evento che dica chi l’ha fatta.

**L’utenza del canale si configura** (deciso il 2026-10-17). Fino alla
0.20.1 il canale era chiunque avesse scritto un campo che scrive solo
lui (esito, identità, sigillo). Con l’import aperto ai referenti non
regge: chi importa `owned_by` su una riga nuova di un collega, prima che
il giro vi abbia scritto, sarebbe l’unico «canale» della riga, e il
cancello guarderebbe i suoi diritti e la chiave di un account nuovo
andrebbe a lui. Dalla 0.21.0 il canale è l’utenza REDCap che possiede il
token del registro, nominata da `UBEP_CANALE_UTENTE` e passata al
pacchetto come `channel_account`
([`log_channel_accounts()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_accounts.md)):
è il canale anche su una riga dove non ha ancora scritto, e **le
scritture di ogni altro account sui campi del canale si ignorano**
(deciso il 2026-10-17): non rendono ambigua la riga e non diventano
«canale». Fino a quella decisione la rendevano ambigua, e una riga
ambigua restava ferma per sempre, perché il log non si cancella: bastava
un CSV importato per errore con le colonne del canale. Solo le scritture
di `owned_by` e di `applied_seal` dell’utenza configurata si credono. I
nomi sono digitati a mano sulla macchina, quindi si confrontano senza
badare alle maiuscole.

- **Tre casi lasciano la riga senza proprietario stabilito.** Una
  scrittura di `owned_by` senza autore leggibile più recente di quella
  del canale (o, se il canale non ne ha scritte, una qualunque): non
  nomina nessuno, ma potrebbe essere del canale. Un creatore che il log
  delle creazioni non nomina, su una riga in cui il canale non ha mai
  scritto `owned_by`. E una scrittura di `owned_by` del canale che non
  ha la forma della sua porta, `owned_by = '<valore>'` e nient’altro:
  con altri campi accanto, dove finisce un valore e comincia il seguente
  non si distingue da un apostrofo dentro un nome. Nei tre casi il giro
  ferma la riga su `TRASPORTO_AUTORE_NON_LEGGIBILE`, non esegue niente,
  e la riga va solo a IT, nella mail per giro «Senza proprietario» (fino
  alla 0.31.1 con la frase «referente della riga non stabilito»); la
  chiave non va a nessuno. Il primo e il terzo non si risolvono da soli:
  il log non dimentica, e il giro non scrive `owned_by` su una riga di
  cui non conosce il proprietario. Si risolvono a mano: IT importa con
  il token del canale il solo `owned_by`, con il nome del proprietario,
  nella forma della porta. È una scrittura del canale, sta sopra quella
  storta, ed è lei che si legge. Se il campo mostra già quel nome gli
  import sono due, il primo che lo svuota (con
  `overwriteBehavior = overwrite`: con `normal` l’API ignora un valore
  vuoto) e il secondo che lo riscrive, perché REDCap non registra un
  import che lascia il valore com’è; uno `owned_by` vuoto non nomina
  nessuno, e non nasconde la scrittura storta. Resta senza uscita un
  caso raro, accettato il 2026-10-27: la scrittura storta cade dentro un
  giro, fra la sua lettura del log e il suo sigillo, e quando quel
  sigillo diventa il penultimo il proprietario del tratto che apre si
  legge sotto di lui, dove nessuna scrittura nuova arriva. Ogni modifica
  della riga ha allora un autore non stabilito, e la riga resta ferma;
  l’uscita è cancellarla e farla ricreare a un referente. Come REDCap
  registri nel log un apostrofo dentro un valore, con un escape o com’è,
  non è misurato: il valore si legge intero fra il primo apostrofo e
  l’ultimo, e con un escape il nome letto porterebbe anche il segno
  dell’escape, quindi non sarebbe quello del referente. Va misurato
  prima che la porta scriva un proprietario con l’apostrofo nel nome
  utente.
- **Una scrittura estranea di un campo di intento** (`username`
  compreso) resta una modifica del suo autore, con le colonne del canale
  accanto o no: la riga aspetta l’approvazione del proprietario come per
  ogni altra modifica.
- **Senza l’utenza** (`channel_account = NULL`, il valore predefinito
  nel pacchetto) nessuna scrittura di `owned_by` si crede: il
  proprietario è il creatore, o non è stabilito su una riga ambigua,
  nessuna riga passa, e il giro non scrive `owned_by`, perché
  scriverebbe il creatore sopra un passaggio deciso da un giro
  configurato. Il canale si indovina allora da chi ha scritto i suoi
  campi, due account che li scrivono rendono la riga ambigua, e il
  sigillo si legge dal campo, come fino alla 0.20.1. È il comportamento
  sicuro per chi chiama il pacchetto senza configurarlo. Le due
  lavorazioni, `dev/runner-canale.R` e `dev/runner-rapporto.R`,
  rifiutano di partire senza la variabile (§8).
- **Se l’account del token del canale cambia**, `UBEP_CANALE_UTENTE`
  elenca la nuova utenza e la vecchia, separate da virgole: le scritture
  della vecchia, passaggi e sigilli, restano credute finché è
  nell’elenco. Un’utenza tolta dall’elenco diventa un altro account: i
  suoi passaggi non valgono più, e le righe che ha sigillato tornano mai
  eseguite, quindi una mano altrui nella loro storia le ferma in attesa
  del proprietario. Il cambio è un evento da preparare, non una modifica
  di configurazione da fare in un momento qualunque. La vecchia utenza
  resta nell’elenco ma perde il token e il diritto di import sul
  registro: finché è elencata, ciò che scrive si crede come del canale.
- **Nessuna persona usa un’utenza dell’elenco.** Le scritture delle
  utenze di `UBEP_CANALE_UTENTE` sono del canale: non sono modifiche di
  nessuno, quindi chi scrivesse da una di loro sarebbe invisibile come
  autore, e i suoi `owned_by` e `applied_seal` si crederebbero come
  passaggi ed esecuzioni. Sono utenze di servizio, e il loro token lo
  usa solo la lavorazione.
- **Un’utenza che il log non ha mai visto ferma il giro.** Se nel log
  dei proprietari c’è almeno un sigillo e nessuna delle utenze elencate
  vi ha mai scritto un campo del canale, il nome è sbagliato, o la
  vecchia utenza è stata tolta prima che la nuova scrivesse: il giro si
  ferma prima di giudicare qualunque riga, con
  `TRASPORTO_REGISTRO_CANALE_ASSENTE` negli errori del record
  ([`log_channel_absent()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_absent.md)).
  Il controllo conta un `applied_seal` scritto da chiunque: un registro
  mai servito dal canale, ma con un sigillo importato da un referente,
  fa fermare il giro finché il canale non ha scritto. Su un registro
  senza nessun sigillo non si ferma: non c’è ancora un canale da aver
  visto.

**Quando il registro degli eventi non basta.** Un autore che il log non
stabilisce lascia la riga ferma: «non ho potuto stabilire chi è stato»
non è «è stato il proprietario». Vale quando una modifica di intento ha
un autore vuoto, sopra l’ultima esecuzione o nel tratto scoperto: la
riga prende `held`, ma l’approvazione del proprietario non la sblocca.
Il cancello non ha di chi giudicare i diritti, e la riga approvata si
ferma su `TRASPORTO_AUTORE_NON_LEGGIBILE`, il codice del caso seguente.
Ne esce quando il proprietario riscrive quel campo, cambiandolo e
rimettendolo (sopra, «La via d’uscita da una scrittura di chi non ha
diritti»): l’ultima scrittura del campo è allora sua, e ha un autore.
Una `owned_by` con l’autore vuoto sopra quella del canale ferma invece
la riga finché IT non riscrive `owned_by` con il token del canale
(sopra, i tre casi senza proprietario stabilito). Gli autori vuoti sono
probabilmente irraggiungibili, perché REDCap registra in ogni evento
l’utente autenticato; che nel log del registro non ci siano eventi con
`username` vuoto va verificato prima del rilascio.

Diverso è il caso in cui il log **non si legge**, o il proprietario non
è stabilito (il creatore non è nominato, o una `owned_by` senza autore
sta sopra quella del canale, o una `owned_by` del canale non ha la forma
della sua porta, o, senza l’utenza configurata, due account hanno
scritto i campi del canale): lì non c’è un proprietario a cui chiedere
né un’approvazione che si possa verificare. La riga non prende `held` ma
`TRASPORTO_AUTORE_NON_LEGGIBILE`, lo stesso codice che il cancello dà a
una riga senza autore: torna in coda da sola al giro dopo, non si
esegue, e il messaggio dice che il guasto è nostro invece di chiedere un
sigillo che non approverebbe niente. Fino alla 0.18.0 prendeva `held`,
con «Modificata da: non stabilito» e la mail a `requested_by`; dalla
0.21.0 l’esito di queste righe va solo a IT (dalla 0.32.0 in una mail
per giro senza proprietario). Il codice del registro (per esempio
`TRASPORTO_REGISTRO_RIFIUTATO`) va negli `errori` del record del giro:
la riga dice che cosa non si è potuto stabilire, il record perché.

**Il messaggio.** Sta nella mail per giro del proprietario, non di
`requested_by`, nel gruppo «Serve un tuo intervento». Nomina chi ha
cambiato la riga e porta il sigillo da incollare, e dice che può
approvare il referente della riga oppure IT. Dice anche che cosa fa
l’approvazione: al giro dopo la modifica si esegue se chi l’ha scritta
ha *User Rights* con *Full Access* sul progetto, altrimenti il giro la
rifiuta con `DATO_AMBITO_NON_AUTORIZZATO`; e approvare la modifica di
altri cede la riga a chi l’ha scritta per ultimo, salvo che sia solo una
revoca. Fino alla 0.20.1 diceva soltanto che la modifica, approvata,
diventava effettiva al giro dopo. Lo stesso sigillo sta nel dettaglio
dell’esito, `SIGILLO_DIVERSO:<sigillo>` (dalla 0.32.0 il codice non
compare nella mail, che porta solo il sigillo), ed è questo che porta il
sigillo nuovo al proprietario quando la riga cambia ancora mentre è
ferma: il dettaglio cambia con lei, l’esito risulta cambiato e il
messaggio riparte.

Quattro cose da sapere quando si tocca questo meccanismo:

- **il sigillo copre ciò che è stato chiesto, non ciò che è successo.**
  Se si muovesse quando il giro scrive l’esito, ogni riga applicata
  sembrerebbe modificata un giro dopo: il meccanismo accuserebbe se
  stesso, su ogni riga, per sempre;
- **il sigillo si calcola sulla riga che il giro sta per lasciare**, non
  su quella che ha letto. Il giro risolve `username` e lo riscrive nella
  stessa passata, e `username` sta dentro al sigillo perché cambiarlo
  cambia a chi si dà l’accesso. Sigillare la riga come letta sarebbe lo
  stesso difetto di sopra, per mano del giro invece che dell’esito. Per
  la stessa ragione il sigillo che il messaggio chiede di incollare è
  quello della riga con lo `username` risolto: è su quella riga che il
  proprietario lo incolla;
- **il campo di approvazione sta fuori dal sigillo pur non essendo
  `@READONLY`.** Porta il sigillo che approva, quindi scriverlo non può
  spostare ciò che confronta. È il primo campo per cui «scritto dal
  canale» e «fuori dal sigillo» smettono di essere lo stesso insieme, ed
  è per questo che sono due liste;
- **un campo di intento aggiunto al dizionario sposterebbe tutti i
  sigilli insieme.** I campi di intento si derivano dal dizionario
  impacchettato, e un campo in più, anche vuoto, entrerebbe nel sigillo
  di ogni riga: al primo giro dopo il rilascio ogni riga applicata
  risulterebbe cambiata, nessuna avrebbe un autore dopo l’ultima
  esecuzione, e tutte aspetterebbero il proprio proprietario, con una
  chiamata al log per ciascuna a ogni giro. Per questo, dalla 0.22.0, un
  campo di intento aggiunto dopo i primi sigilli sta in un elenco,
  [`register_late_seal_fields()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_late_seal_fields.md),
  ed entra nel sigillo solo quando è pieno, dopo gli altri, come
  `<nome>=<valore>`: vuoto, il sigillo è quello di prima, bit per bit.
  Il primo è `distinct_username` (più sotto, «Una persona da creare»).
  Un campo di intento aggiunto d’ora in poi va nell’elenco, e un test
  fallisce finché non c’è. `owned_by` non produce questo effetto: è un
  campo del canale e sta fuori dal sigillo.

L’approvazione vale a tre condizioni: porta il sigillo di **quella**
versione della riga, viene dal **proprietario di allora** o da IT, ed è
**più recente di ciò che approva**, cioè sta sopra l’ultima esecuzione e
sopra ogni modifica di altri
([`log_approval_stands()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_approval_stands.md)).
La terza serve perché `approved_seal` non si azzera mai: senza,
un’approvazione già eseguita tornerebbe a valere ogni volta che la riga
riprende quel contenuto, e varrebbe un sigillo incollato prima della
modifica, che si può calcolare in anticipo perché è un hash pubblico dei
campi di intento. Le ultime due si verificano sul registro degli eventi
di REDCap, che dice chi era **autenticato** e non che cosa qualcuno ha
scritto in un campo: la stessa ragione per cui `requested_by` non basta
da solo il giorno in cui si concede il Data Import Tool.

Il log della riga si chiede **senza finestra di tempo**, come il log dei
proprietari (`logtype = "record"`, una chiamata per giro, di cui sopra).
Fino alla 0.18.0 si chiedevano le ultime 24 ore di tutto il registro:
una modifica più vecchia restava fuori e l’approvazione dentro, la
modifica risultava senza autore e l’approvazione di chi l’aveva fatta
passava per quella di un altro.

Senza finestra, il log porta anche le **vite precedenti dell’id**.
REDCap riusa gli id dei record cancellati, e dallo svuotamento del
registro del 2026-09-01 le richieste nuove riprendono, una dopo l’altra,
gli id dei collaudi. Il giro legge solo la vita attuale della riga,
dall’ultima creazione in poi
([`log_current_life()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_current_life.md),
attraverso
[`log_of_record()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_of_record.md),
quindi per ogni domanda che fa al log): la modifica di un altro al
collaudo non ferma la richiesta che ne ha preso l’id. Taglia solo la
creazione, che resta nella vita attuale; la cancellazione no, perché la
sua dicitura non è misurata e un evento che le somigliasse dentro la
vita attuale ne toglierebbe le modifiche, nella direzione che concede.
Un log senza creazione si legge intero, come prima.

### Quattro codici del proprietario, del sigillo e dell’account su Entra

Stanno negli `errori` del record del giro, non sulla riga, e dicono che
il registro degli eventi e i campi del registro non concordano. Nessuno
concede niente: la direzione in cui sbagliano è quella che non concede.

**Le azioni di IT che seguono sono dedotte dal codice e non sono state
provate con un caso reale.** Sono una procedura da confermare al primo
caso: chi la esegue la verifica e, se il fatto la smentisce, corregge
qui.

- **`TRASPORTO_REGISTRO_CANALE_ASSENTE`**: il giro si è fermato prima di
  giudicare qualunque riga (il record porta `fermato`, un giro fermato
  prima di agire come nel §5). Nel log dei proprietari c’è almeno un
  sigillo e nessuna delle utenze di `UBEP_CANALE_UTENTE` vi ha mai
  scritto un campo del canale: il nome è sbagliato, o in un cambio di
  token la vecchia utenza è stata tolta dall’elenco prima che la nuova
  scrivesse. Nel registro non c’è niente da riparare. IT confronta ogni
  nome dell’elenco con l’utenza che possiede il token, come la vede
  REDCap; se il token è cambiato di mano, rimette la vecchia utenza
  nell’elenco e **ce la lascia**: tolta, i suoi passaggi e i suoi
  sigilli non valgono più (vedi, sopra, «Se l’account del token del
  canale cambia»). Il giro dopo riparte da solo. Come ogni giro fermato,
  il record porta anche `registro_letto = FALSE`, e suona l’allarme del
  giro fermato prima di agire: qui però il registro è stato letto e il
  token funziona, e il guasto non va cercato lì.
- **`TRASPORTO_PASSAGGIO_NON_REGISTRATO`**: il giro ha passato la riga a
  un altro proprietario e il passaggio non è entrato nel log. Succede
  quando il campo `owned_by` mostrava già il nuovo proprietario, perché
  un import lo aveva scritto prima, e REDCap non registra una scrittura
  che lascia il valore com’è: il giro scrive allora due volte, prima il
  proprietario di oggi e poi il nuovo, e il codice dice che una delle
  due è stata rifiutata. Dalla 0.27.0 il codice vale anche per il
  passaggio a una scrittura sola, il campo che non mostrava ancora il
  nuovo, rifiutata o scaduta. Nel log la riga resta del vecchio
  proprietario. L’esito è già partito, quindi il nuovo proprietario ha
  letto che la riga è sua, e il giro non ritenta: finché una modifica
  sua non viene approvata ed eseguita, le approvazioni le dà il vecchio
  proprietario o IT (§4, «IT approva come il proprietario»). Allo stesso
  modo restano al vecchio proprietario l’esito, la chiave di un account
  nuovo e il rapporto mensile, perché si leggono dal log, e il cancello:
  finché nessuno cambia la riga, giudica il vecchio proprietario a ogni
  giro. Se ha perso i diritti sul progetto, che è spesso la ragione del
  passaggio, la riga va in `data_error` con
  `DATO_AMBITO_NON_AUTORIZZATO`, e l’esito va a lui. IT avvisa il nuovo
  proprietario. La riga ne esce con una modifica del nuovo che resti
  nella riga: si ferma, perché nel log il nuovo non è il proprietario,
  IT la approva al posto del vecchio, il cancello giudica i diritti del
  nuovo, e il giro che la esegue scrive di nuovo il passaggio. Senza una
  modifica del nuovo, l’approvazione di IT non ha niente da sbloccare.
  Con `TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE` accanto la scrittura può
  essere arrivata: leggere nel log di REDCap l’ultima scrittura di *Row
  owner* del canale prima di avvisare.
- **`TRASPORTO_SIGILLO_NON_REGISTRATO`**: una riga eseguita ha nel campo
  `applied_seal` il sigillo che il giro scriverebbe, per un import,
  mentre l’ultimo sigillo del canale nel log è un altro. La porta dei
  sigilli non ha niente da cambiare e REDCap non registra nulla, quindi
  al giro dopo la riga risulta mossa, si rilegge il suo log (una
  chiamata) e si riesegue, a ogni giro e senza posta. Non fa danno, e va
  visto. Per fermarla si cambia con un import il valore di
  `applied_seal` di quella riga: al giro dopo il canale scrive il
  sigillo giusto, la scrittura cambia il valore e il log la registra.
- **`TRASPORTO_ENTRA_ID_NON_REGISTRATO`**, dalla 0.27.0: l’`id`
  dell’account su Entra non è entrato nel registro degli eventi. Succede
  quando una scrittura dell’`id` è stata rifiutata o è scaduta: una
  delle due del giro, se il campo `applied_entra_id` mostrava già il
  valore (prima il vuoto e poi il valore), oppure l’unica, alla prima
  esecuzione e nel riempimento. Non ferma il giro e non muove nessun
  sigillo: il giro dopo lo riscrive. Finché non è nel log il canale non
  crede al valore, e la riga non ha il controllo dell’account. Se si
  ripete, IT guarda i permessi dell’utenza del canale sul registro.

**La stessa mossa sposta il tratto scoperto.** Una riga ferma sul tratto
fra le due ultime esecuzioni (il proprietario di quel tratto non si
stabilisce, o resta una scrittura scoperta che il proprietario non c’è
più a riscrivere) si sblocca nello stesso modo. Riportata la riga al
valore eseguito, IT importa in `applied_seal` un valore qualunque
diverso da quello del campo. Al giro dopo la riga risulta intatta e si
esegue con i diritti del proprietario, che quindi deve averli; la porta
dei sigilli trova nel campo un altro valore e riscrive il sigillo,
REDCap registra la scrittura come un’esecuzione del canale, e il tratto
da rileggere diventa quello fra questa esecuzione e la precedente. Se a
riportare la riga al valore eseguito è IT, le sue scritture cadono nel
tratto nuovo e sarebbero scoperte: prima di importare il sigillo IT
incolla in `approved_seal` il sigillo della riga riportata, di norma
quello che il campo `applied_seal` porta ancora, e l’approvazione le
copre. Anche questa procedura è da confermare al primo caso.

I tre codici che non fermano il giro,
`TRASPORTO_PASSAGGIO_NON_REGISTRATO`, `TRASPORTO_SIGILLO_NON_REGISTRATO`
e `TRASPORTO_ENTRA_ID_NON_REGISTRATO`, stanno negli `errori` del record
del giro, e gli allarmi del §5 li vedono. La regola sugli esiti non
scritti (`ubep-canale-esiti-non-scritti`: giro non fermato,
`fermato == false`, con almeno un errore, `array_length(errori) > 0`)
scatta su qualunque codice negli `errori`, quindi anche su questi tre.
Dal rilascio della 0.21.0 c’è in più una regola dedicata alle scritture
non registrate, `ubep-canale-scrittura-non-registrata`, a gravità 2, che
dalla 0.27.0 porta nella query anche
`TRASPORTO_ENTRA_ID_NON_REGISTRATO`. Per questi codici le notifiche sono
quindi due, quella della regola sugli esiti non scritti e quella della
regola dedicata: è voluto, e non è un errore della sottoscrizione.
`TRASPORTO_REGISTRO_CANALE_ASSENTE` ferma il giro, e lo si vede anche
dal giro fermato prima di agire.

Dalla 0.29.0 sta negli `errori`, con il giro non fermato, anche
`TRASPORTO_GIORNO_CAMBIATO`: la data di Roma è cambiata dopo l’inizio
del giro, prima che scrivesse su un’istanza o creasse una persona, e su
quell’istanza non si è scritto niente, o nessuno è nato. La regola sugli
esiti non scritti suona anche su questo codice, benché gli esiti siano
scritti, e quella sulle irraggiungibili no, perché l’istanza ha
risposto; il runner esce con 1, come per ogni errore. Lo incontra un
giro che passa la mezzanotte di Roma prima di agire, o uno lanciato con
un `at` che non è oggi: i giri del timer, alle 03:00 UTC, no.

Sugli accessi persi la 0.21.0 porta `ubep-canale-accesso-perso`, sulla
colonna `accessi_persi > 0`, a gravità 2.

### Una riga eseguita non cambia coppia

Deciso il 2026-11-09, nella 0.24.0. Una riga che il canale ha sigillato
nella sua vita attuale governa la coppia su cui è stata eseguita:
l’istanza, il progetto e la persona. Eseguita su un’altra coppia,
lascerebbe la vecchia sull’istanza senza nessuna riga che la governi,
perché il giro revoca solo ciò che una riga chiede di revocare; e una
riga revocata spostata altrove toglierebbe un accesso che non ha mai
governato. Il giro confronta quindi ogni riga sigillata, prima del
piano, con la coppia della sua ultima esecuzione. Se il sigillo non si è
mosso, la coppia eseguita è la riga come letta: il sigillo del canale la
copre. Altrimenti la versione eseguita si ricostruisce dal log dei
proprietari e vale solo se il sigillo del canale la conferma
([`log_executed_row()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_executed_row.md),
dalla 0.26.0). Il giro legge il registro, la porta delle identità scrive
il nome risolto, il giro esegue e scrive il sigillo: la versione
eseguita è lo stato del log a un taglio sotto il sigillo, con il nome
che la porta di quel giro ha scritto sopra il taglio. Si provano i tagli
dal sigillo in giù e si prende il primo il cui
[`request_seal()`](https://ubesp-dctv.github.io/ubep.azure/reference/request_seal.md)
è il sigillo del canale. Una scrittura fatta prima della lettura è
eseguita chiunque l’abbia fatta, con un’approvazione o no (lo storico di
prima del 2026-10-14, una correzione di IT); una fatta mentre il giro
girava non lo è, chiunque l’abbia fatta, il proprietario compreso. Dove
nessun taglio coincide (un formato del log che la lettura non conosce,
un log tagliato) la regola della coppia legge il log come la 0.25.0,
[`log_executed_unverified()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_executed_unverified.md);
il rapporto mensile e la revoca sul nome eseguito invece non lo leggono,
e la riga resta col nome non noto. Le forme del log misurate il
2026-11-12 sono scritte nella documentazione della funzione; una
normalizzazione, se una misura la chiederà, va in
[`log_value_as_register()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_value_as_register.md),
che la ricostruzione e il rapporto leggono tutti e due.

Un campo è scritto in un evento del log solo dove un campo comincia,
all’inizio dei dettagli o dopo una virgola, seguito da `=` e
dall’apostrofo
([`log_field_at()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_field_at.md),
dalla 0.26.0). Prima i tre nomi dentro *Read back as*, che il canale
scrive come `role_name=...; dag_name=...; expiration=...`, si leggevano
come scritture di ruolo, gruppo e scadenza su ogni riga (misurato il
2026-11-12); sul registro di produzione non hanno cambiato nessuna
decisione.

La regola è
[`pair_change()`](https://ubesp-dctv.github.io/ubep.azure/reference/pair_change.md),
con cinque codici:

- **`DATO_COPPIA_CAMBIATA`**, `data_error`: `server` o `project_id`
  diversi da quelli eseguiti, oppure una scrittura dei campi della
  persona (nome, cognome, indirizzo di contatto) per cui il giro
  servirebbe un altro account o creerebbe una persona. Vale chiunque
  abbia scritto, il proprietario compreso, e anche con un’approvazione:
  viene prima di `held`, che chiederebbe un’approvazione che non può far
  passare niente, e prima dei codici dell’identità. L’esito va al
  proprietario con IT in copia, dice che cosa la riga chiede ora, su che
  cosa era eseguita e chi l’ha cambiata. Le uscite sono due: riportare i
  campi ai valori eseguiti, e la riga torna com’era (un campo riportato
  al valore eseguito non è una modifica); oppure, per un’altra persona o
  un altro progetto, riportare i campi, revocare questa richiesta e
  crearne una nuova. Una revoca senza i campi riportati resta ferma
  quando si sono mossi istanza o progetto, perché colpirebbe la coppia
  nuova, e quando la persona nuova andrebbe creata; con la sola persona
  riscritta su un account che esiste toglie il nome eseguito (la regola
  della revoca, sotto). Dalla 0.28.0 il messaggio dice che la revoca
  resta ferma solo quando resta ferma. Dalla 0.29.0 resta ferma anche su
  una riga chiusa su una persona assente, riattivata o no, con la
  persona riscritta e un nome che il canale le ha concesso: la regola
  della coppia legge il nome concesso (sotto, «La riga chiusa»), e la
  riga non revoca la persona scritta, che non ha mai servito.
- **`TRASPORTO_NOME_RIASSEGNATO`**, `transport_error`, dalla 0.27.0: il
  nome utente eseguito è ora di un altro account su Entra, con un altro
  `id` (cancellato e ridato, o ricreato a mano). La risoluzione può non
  vederlo: con il recapito interno e gli stessi nome e cognome la riga
  restava `applied`. Mai su una riga revocata, che governa la sua
  coppia. Dalla 0.28.0 anche su una riga con l’`id` chiusa su una
  persona assente e riattivata, il cui ultimo sigillo, quello della
  chiusura, non nomina nessuno; dalla 0.29.0 anche senza `id`, quando
  l’account che porta il nome concesso è nato dopo la sua prima
  esecuzione (sotto, «La riga chiusa»). L’esito va al proprietario con
  IT in copia, e dice che la riga non va modificata. Il proprietario la
  revoca in ogni caso, perché il nome eseguito, con l’accesso, è ora di
  un altro account, e la revoca toglie il nome eseguito (la regola della
  revoca, sotto; sulla riga chiusa e riattivata non sempre, «La riga
  chiusa»); se alla persona l’accesso serve ancora, compila poi una
  richiesta nuova. Dalla 0.28.0 il messaggio lo dice così; prima
  chiedeva la revoca solo se l’accesso non serviva più. IT verifica su
  Entra chi porta il nome e da quando (*Audit logs*), e sulle istanze i
  diritti del login con quel nome, che il nuovo titolare può avere
  ereditato anche su altri progetti. Dalla 0.29.1 il messaggio dice
  anche che, se il nuovo titolare è la persona di prima con l’account
  ricreato a mano, la riga revocata tiene la coppia contro la richiesta
  nuova finché IT non la cancella, a revoca `applied`: la richiesta
  nuova risolve lo stesso nome. Con il nome passato a un’altra persona
  la richiesta nuova prende una collisione e un altro nome, e nessuna
  coppia la ferma (misurato sul registro di prova).
- **`TRASPORTO_ACCOUNT_RINOMINATO`**, `transport_error`, dalla 0.27.0:
  nessuno porta il nome eseguito, e l’account dell’`id` è su Entra sotto
  un altro nome, che il messaggio dice. Prima era
  `TRASPORTO_IDENTITA_CAMBIATA` con il recapito esterno e
  `DATO_RECAPITO_INTERNO_INESISTENTE` con quello interno. L’esito va al
  proprietario con IT in copia, e dice che la riga non va modificata.
  L’uscita è la revoca della riga e una richiesta nuova. Dalla 0.28.0
  vale anche quando il referente ha scritto nella riga la persona come
  la porta ora l’account (un cognome cambiato): la risoluzione trova
  l’account dell’`id` sotto il nome nuovo, e non è un’altra persona.
- **`TRASPORTO_IDENTITA_CAMBIATA`**, `transport_error`: il giro
  servirebbe un altro account, o ne creerebbe uno, e nella riga nessuno
  ha scritto la persona. È l’account che è cambiato su Entra:
  cancellato, rinominato su una riga senza `id`, o con nome o cognome
  corretti in modo che la riga non lo trova più. Fino alla 0.23.0 il
  giro eseguiva il nome nuovo senza dire niente, ricreava l’account
  cancellato con lo stesso nome (che su REDCap ritrova tutti i diritti
  di prima) o ne creava un secondo per la stessa persona. L’esito va al
  proprietario con IT in copia, e dice che la riga non va modificata.
  Una riga revocata con la versione eseguita certa (sigillo fermo, o
  ricostruzione verificata) e con istanza e progetto eseguiti non prende
  né questo codice né quello della sua identità: revoca il nome utente
  eseguito, qualunque cosa dica la risoluzione, un account rinominato,
  un recapito interno che il tenant non ha più, `ambiguous` o una
  collisione senza risposta
  ([`revocation_exits()`](https://ubesp-dctv.github.io/ubep.azure/reference/revocation_exits.md),
  dalla 0.26.0). Solo un nome che il canale ha eseguito sulla riga in
  una versione non revocata
  ([`log_granted_names()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_granted_names.md)):
  una richiesta ritirata prima che la persona nascesse è sigillata sotto
  il nome che il giro avrebbe creato, anche la proposta di una
  collisione, e quel nome può diventare di un altro. Per tutto il giro
  il nome della riga è quello eseguito, sigillo compreso, così il giro
  dopo trova la riga intatta e non revoca il nome nuovo. Dove il
  registro tiene un altro nome (scritto dalla porta della 0.24.0 o della
  0.25.0) la porta delle identità riscrive quello eseguito; se il
  registro rifiuta la scrittura, la riga si ferma sul codice del
  registro, senza revoca e senza sigillo nuovo, e il giro dopo la rifà.
  È l’uscita per un account rinominato che resta tale (dalla 0.27.0 con
  il suo codice): il proprietario revoca la riga vecchia e ne crea una
  nuova, e IT non concede a mano su una coppia che una riga revocata
  governa, perché il giro la revoca. Dalla 0.27.0 per un account
  rinominato su una riga con l’`id` il codice è
  `TRASPORTO_ACCOUNT_RINOMINATO`, e `TRASPORTO_IDENTITA_CAMBIATA` resta
  per l’account cancellato e per la risoluzione che trova un altro
  account su una riga senza `id`. Una riga revocata la cui persona non è
  più nel tenant, senza che nessuno l’abbia scritta, si chiude invece
  come prima, `applied` con `absent`, prima delle istanze (deciso il
  2026-11-10): non c’è nessuno da creare, e il vecchio login lo toglie
  IT. Restano su questo codice una riga revocata che il log non
  verifica, una riga nata revocata (dalla 0.27.0, se il suo account è
  stato rinominato, su `TRASPORTO_ACCOUNT_RINOMINATO`), e ogni riga se
  l’utenza del canale non è configurata: limiti accettati, nel verso che
  revoca meno. La riga attiva riparte da sola quando la risoluzione
  ritrova l’account eseguito, per esempio un account cancellato e
  ripristinato, e dalla 0.29.0 anche la riga chiusa e riattivata senza
  `id`, se il ripristino conserva la data di creazione dell’account
  (atteso, non provato). Dalla 0.29.0 si ferma su questo codice anche la
  riga chiusa e riattivata il cui account il giro non sa giudicare: la
  guardia del riempimento non decide (data di creazione illeggibile, due
  titolari del nome, nessun istante della prima esecuzione, un `id` che
  la porta rifiuterebbe), il log non verifica il nome concesso su una
  riga eseguita più volte, o non dice chi ha scritto l’`id`. Il
  messaggio ha un paragrafo suo (colonna `reopened_undecided`
  dell’identificazione): IT verifica su Entra quando è stato creato
  l’account che porta il nome (*Created date time* fra le proprietà
  dell’utente; gli *Audit logs* tengono da 7 a 30 giorni, e bastano solo
  per un cambio recente), il proprietario revoca la riga e compila una
  richiesta nuova; con un account trovato IT toglie a mano il vecchio
  login e cancella la riga vecchia quando la revoca è `applied`; senza,
  la riga revocata si chiude e non tiene la coppia contro la richiesta
  nuova.
- **`TRASPORTO_ACCOUNT_DIVERSO`**, `transport_error`, dalla 0.31.0 (C2
  della revisione della 0.30.2): sulla riga chiusa rimasta revocata, con
  la persona riscritta, la persona scritta risolve sul nome concesso,
  che ora è di un account con un `id` diverso da `applied_entra_id`, di
  solito un omonimo il cui recapito il referente ha scritto dopo la
  fermata su `DATO_RECAPITO_NON_IDENTIFICA`, o che un’importazione ha
  portato. Fino alla 0.30.2 la revoca toglieva quel nome dal progetto,
  anche un accesso che il nuovo titolare vi aveva per una richiesta sua.
  Viene dopo `DATO_COPPIA_CAMBIATA`, che resta per un altro nome; lo
  dice
  [`closed_account_change()`](https://ubesp-dctv.github.io/ubep.azure/reference/closed_account_change.md).
  L’esito va al proprietario con IT in copia, e dice di non modificare
  la riga né il recapito: IT verifica l’account, toglie a mano il
  vecchio login dal progetto, se c’è ancora, e cancella la riga. Con
  l’account dell’`id`, una correzione della stessa persona, la revoca va
  avanti come prima; senza `id` creduto il giro non lo sa dire, e la
  riga va avanti come prima.

In tutti i casi sull’istanza non si scrive niente, nessuno nasce su
Entra, il sigillo e il proprietario restano, e dalla 0.26.0 la porta
delle identità non scrive né il nome né il verdetto: il registro tiene
il nome eseguito. Lo stesso su una riga sigillata di cui il giro non ha
potuto giudicare la coppia (log dei proprietari non letto, riga cieca).
La porta scrive dopo la lettura del log dei proprietari, quindi la sua
scrittura del giro non dice più che il canale c’è:
[`log_channel_absent()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_absent.md)
conta solo i sigilli scritti nella forma della porta dei sigilli
([`log_seals_door()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_seals_door.md)),
e un import di un referente con la riga e il suo sigillo non ferma più
ogni giro su un registro dove il canale non ha mai scritto. Un sigillo
importato da solo, in quella forma, lo ferma ancora: dal log non si
distingue dal canale configurato con un nome sbagliato. Una riga
sigillata la cui risoluzione non nomina nessuno, `ambiguous` o una
collisione senza risposta, resta sul codice della sua identità come
prima, se è attiva: non concede niente, e la correzione del referente la
porta o alla stessa persona o a uno dei due casi. Su quella riga la
porta non scrive né il nome né il verdetto, dalla 0.27.0: il registro
tiene il nome eseguito, e la riga trattenuta chiede il sigillo del nome
eseguito, così l’approvazione del proprietario passa. Prima la porta
scriveva la proposta, o il nome vuoto, e il sigillo si muoveva per mano
del canale. Su una riga ferma sul codice della sua identità la mail dice
il nome eseguito alla riga del nome utente risolto, invece di «non
ancora stabilito» o della proposta. Su una riga mossa che non nomina
nessuno, `TRASPORTO_IDENTITA_CAMBIATA` dice «Account trovato ora:
nessuno», non più la proposta. Una riga sigillata dal canale il cui
campo `applied_seal` un import ha svuotato è una candidata del passo 3b
(§4, «Una persona da creare»); se la persona non è più su Entra e REDCap
conosce il nome composto, la risoluzione dà una collisione, e per la
regola della coppia una persona da creare su una riga eseguita è
un’altra persona: `TRASPORTO_IDENTITA_CAMBIATA`, come nella 0.25.0. La
riga continua a far chiedere alle produzioni a ogni giro finché qualcuno
non la sistema. Le righe mai eseguite cambiano come prima.

**La riga chiusa** (dalla 0.29.0, voce 14 dei limiti). È la riga il cui
ultimo sigillo del canale ha il nome vuoto: la revoca chiusa su una
persona non più nel tenant. Riattivata, il suo nome eseguito è il più
recente di
[`log_granted_names()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_granted_names.md),
verificato dal suo sigillo, per tutto il giro: il controllo
dell’account, la regola della coppia, le rivendicazioni dei doppioni e
il messaggio, anche quando il log non verifica la versione della
chiusura. Con l’`id` creduto il controllo è quello di ogni riga
eseguita; senza, decide la guardia del riempimento, datata dalla prima
esecuzione del nome oltre la chiusura: nato prima, la riga concede e il
giro scrive l’`id` nello stesso giro; nato dopo,
`TRASPORTO_NOME_RIASSEGNATO`; nessun titolare, la regola della coppia
come prima. Rimasta revocata, la riga chiusa revoca come prima, salvo
con la persona riscritta su una riga a cui il canale ha concesso un
nome, che la ferma su `DATO_COPPIA_CAMBIATA` (dalla 0.31.0 su
`TRASPORTO_ACCOUNT_DIVERSO` quando la persona scritta risolve sul nome
concesso, di un altro account, e la riga porta l’`id` creduto; senza,
revoca come prima): la riga chiusa che non ha mai concesso niente,
riscritta mentre è revocata, revoca la persona scritta come prima. Il
messaggio di ogni fermata della riga chiusa, anche rimasta revocata,
nomina il nome concesso, dove la coppia del log ha il nome vuoto. Dove
serve la coppia senza la sostituzione, la si usa: `revocation_stays` si
calcola sulla coppia del log, e su una riga chiusa vale `"yes"`, il che
è vero. Un limite resta, nel verso che non concede: revocata con un
account trovato, la riga chiusa si chiude di nuovo sul nome che il giro
trova ora, non sul vecchio login, e tiene la coppia contro la richiesta
nuova (senza account trovato si chiude e non la tiene); i messaggi delle
sue fermate sull’account (colonna `closed_reopened`) dicono che il
vecchio login lo toglie IT e che IT cancella la riga vecchia quando la
revoca è `applied`. Dalla 0.29.1 la colonna vale anche su
`TRASPORTO_NOME_RIASSEGNATO`, con un testo suo: se il nome è passato a
un’altra persona, la revoca non tocca l’istanza (sul registro di prova
la riga revocata si ferma sulla collisione del nome composto) e
l’accesso rimasto lo toglie IT; con l’account ricreato a mano per la
persona di prima la revoca toglie l’accesso al nome, e la riga revocata
tiene la coppia come sopra. Dalla 0.30.2, con un omonimo, la riga
revocata si ferma su `DATO_RECAPITO_NON_IDENTIFICA`; la colonna
`closed_revoked` (riga chiusa e revocata) fa dire alla mail di quel
codice di non cambiare il recapito e di scrivere a IT: col recapito
dell’omonimo il giro dopo poteva revocare il nome dal progetto, anche un
accesso suo (misura della 0.30.2). Dalla 0.31.0 quella riga, se ha
l’`id` creduto, si ferma invece su `TRASPORTO_ACCOUNT_DIVERSO` (sopra);
senza, revoca come prima.

Che una persona sia stata scritta si legge dalla versione eseguita:
nome, cognome o indirizzo di contatto del registro letto diversi da
quelli eseguiti, chiunque li abbia scritti e anche sotto il sigillo,
mentre il giro girava. Dove la versione non è verificata, dal log della
riga sopra il sigillo, come prima
([`log_change_authors()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_change_authors.md)
sui tre campi). Una riga il cui sigillo non si è mosso porta la persona
eseguita: un account rinominato su Entra non muove il sigillo, perché il
registro letto ha ancora il nome vecchio.

**L’account su Entra, dalla 0.27.0.** Dal primo giro dopo l’esecuzione
la riga porta l’`id` dell’account a cui il canale ha dato l’accesso (§4,
«Il giro scrive da cinque porte»), e a ogni giro lo si confronta con la
spazzata di Entra. L’ordine dei controlli è
`TRASPORTO_AUTORE_NON_LEGGIBILE`, `DATO_COPPIA_CAMBIATA`,
`TRASPORTO_NOME_RIASSEGNATO`, `TRASPORTO_ACCOUNT_RINOMINATO`,
`TRASPORTO_ACCOUNT_DIVERSO` (dalla 0.31.0, solo sulla riga chiusa
rimasta revocata con la persona riscritta e l’`id` creduto),
`TRASPORTO_IDENTITA_CAMBIATA`, `held`, i codici dell’identità. Il
controllo vale solo sulle righe con la versione eseguita certa, come la
revoca sul nome eseguito (deciso il 2026-11-14: con un nome eseguito
sbagliato darebbe un falso `TRASPORTO_NOME_RIASSEGNATO`, il codice che
manda IT a togliere diritti), e non su una riga che esce dalla revoca.
Con due titolari del nome, o con due account con lo stesso `id`, non dà
niente.

Le righe eseguite prima della 0.27.0 non hanno l’`id` e lo prendono
dalla spazzata, una volta
([`entra_fill()`](https://ubesp-dctv.github.io/ubep.azure/reference/entra_fill.md)),
se un solo account porta il nome eseguito ed è nato prima del primo
sigillo del tratto più recente di esecuzioni di quel nome
([`report_person_since()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_person_since.md)),
attraverso le chiusure su una persona assente (dalla 0.29.0,
`across_closures`): datato dalla riattivazione, un account nato dopo la
prima esecuzione e prima della riattivazione passava, e una riga
concessa di nuovo da una versione precedente prendeva l’`id` del nuovo
titolare. Il rapporto mensile tiene il tratto come prima. Il confronto
si fa fino alla fine di quel minuto, il log essendo in ora di Roma e
Graph in UTC. Nato dopo, è un nome ridato, `TRASPORTO_NOME_RIASSEGNATO`.
Il primo sigillo del tratto e non l’ultimo: un nome ridato e poi una
riesecuzione per un cambio di ruolo passerebbero. Un `id` che la porta
rifiuterebbe, con un apice, non si scrive. Dalla 0.29.0
[`entra_fill()`](https://ubesp-dctv.github.io/ubep.azure/reference/entra_fill.md)
distingue il non saper decidere (`undecided`) dal non avere niente da
dire (nessun titolare, nessun nome): sulla riga chiusa e riattivata il
primo ferma la riga, su ogni altra riga sono la stessa cosa. Il
riempimento scrive l’`id` anche su una riga ferma per un’altra ragione:
descrive l’account eseguito, non ciò che la riga chiede ora, e aggiunge
solo fermate. Limiti noti: la guardia non vede un account più vecchio
rinominato sul nome liberato, e una riga col sigillo mosso e non
verificata resta senza il controllo.

**Il doppione guarda anche le righe che il giro non serve.** La riga più
vecchia di una coppia la tiene anche quando il giro la ferma:
trattenuta, cieca, ferma sull’identità o per un cambio di coppia. La
coppia che tiene è quella eseguita, se è nota, altrimenti quella che la
riga nomina col nome utente risolto; una riga ferma per un cambio di
coppia tiene quella eseguita. Una revoca chiusa su una persona che il
tenant non tiene più non tiene nessuna coppia: la richiesta nuova per
quella persona, quando torna, la crea. Una riga più recente sulla stessa
coppia prende `DATO_COPPIA_DUPLICATA`. Fino alla 0.23.0 il confronto si
faceva solo fra le righe servite, e la più recente si eseguiva con i
diritti di chi l’aveva scritta finché la vecchia restava ferma.

Nel modulo, `server` e `project_id` portano
`@IF([applied_seal] <> "", @READONLY, "")`: di sola lettura quando la
riga ha un sigillo. Il *Data Import Tool* resta aperto, ed è lì che
agisce la regola. Il confronto del dizionario conta solo il `@READONLY`
che vale su ogni riga, fuori da un `@IF`
([`dictionary_readonly()`](https://ubesp-dctv.github.io/ubep.azure/reference/dictionary_readonly.md)),
quindi il pacchetto e il dizionario si aggiornano in qualunque ordine.
Dalla 0.25.0 conta anche solo il tag nudo: `@READONLY-SURVEY` vale solo
sul questionario, sul modulo il campo resta scrivibile, e non conta.

### La scadenza naturale e la revoca di una coppia già tolta

Deciso il 2026-11-10, nella 0.25.0. Due righe che il canale ha eseguito
non vanno più in errore per un fatto che non chiede niente a nessuno.

**L’ultimo giorno passato.** Il controllo della data passata
([`validate_request()`](https://ubesp-dctv.github.io/ubep.azure/reference/validate_request.md))
vale solo per una riga che scriverebbe una scadenza nuova: mai eseguita,
o cambiata dopo il sigillo. Una riga eseguita e intatta, cioè col
sigillo del canale presente e fermo, entra nel piano con la sua data
anche quando è passata (`register_to_desired(executed = )`): la scadenza
la applica REDCap sull’accesso, e il giro confronta l’istanza con la
riga come ogni notte. Stessa scadenza: `applied`, niente scritto,
nessuna mail. Una scadenza prorogata a mano nel progetto torna come
nella riga, e l’accesso si chiude. Fino alla 0.24.0 la riga andava in
`DATO_SCADENZA_NON_VALIDA` al primo giro dopo la scadenza, e la WI
diceva di scrivere una data non passata o di svuotare il campo: tutte e
due riaprivano l’accesso. Una coppia che l’istanza non ha più sotto
nessuna grafia del nome utente (REDCap lo confronta senza maiuscole,
`present()`), perché qualcuno ha tolto la persona dopo la scadenza (lo
può fare chi governa il progetto), non si riscrive: sarebbe un accesso
già finito e una mail di accesso alla persona. Il giro la lascia fuori
dalle scritture (`lapsed`) e chiude la riga `applied` con *Read back as*
`absent`, come una revoca già eseguita: niente scritto, nessuna mail
alla persona, e a ogni giro dopo lo stesso esito, senza mail. Al
proprietario arriva una riga nella mail per giro, una volta, nel gruppo
«Fatto», che dice che la persona non è più sul progetto e che il canale
non ha scritto niente
([`mail_round_applied_case()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_applied_case.md),
fino alla 0.31.1 `mail_status_words()`); per una riga che la 0.24.0
aveva fermato su `DATO_SCADENZA_NON_VALIDA` è la mail che sostituisce
l’errore. Il sigillo non si muove: la riga è intatta e non c’è niente da
riscrivere. Se qualcuno rimette la persona a mano, il giro la confronta
con la riga: stessa scadenza, `noop`; un’altra, riportata a quella della
riga, e l’accesso si chiude. In tutti e due i casi la persona è sul
progetto e non può entrare: dalla 0.26.0 la riga della mail al
proprietario dice che l’ultimo giorno di accesso della richiesta è
passato e che REDCap non la fa entrare, non che l’accesso è concesso
([`mail_round_applied_case()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_applied_case.md),
con
[`mail_expiration_reached()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_expiration_reached.md),
quando la scadenza memorizzata in *Read back as* non viene dopo il
giorno di Roma di `outcome_at`, quello con cui REDCap giudica le
scadenze, dalla 0.28.0; prima era il giorno UTC). Per riaprire l’accesso
il referente sposta la data: la riga è allora cambiata dopo il sigillo,
e la persona viene creata di nuovo e riceve la mail d’accesso. Una riga
cambiata dopo il sigillo o mai eseguita resta rifiutata su una data
passata, con la persona sul progetto o senza. Una persona ancora sul
progetto con un nome utente che differisce solo nelle maiuscole, perché
su Entra è cambiato, non è una persona tolta: il giro la cerca sotto il
nome che l’istanza tiene (`held_as()`) e la tratta come con le stesse
maiuscole, `noop` o la scadenza riportata a quella della riga (dalla
0.26.0; fino alla 0.25.0 la riga prendeva `DATO_SCADENZA_NON_VALIDA`).
Una data che non è una data è rifiutata su ogni riga. Il rapporto
mensile continua a contare la riga, come ogni riga scaduta e non
revocata, finché nessuno la revoca (`keep` di
[`report_rows()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_rows.md)
e `conta` di
[`report_scope()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_scope.md)).

**La revoca senza nessuno con i diritti.** Una revoca rifiutata dal
cancello con `DATO_AMBITO_NON_AUTORIZZATO` (il proprietario ha perso
*User Rights*, o il suo accesso al progetto è scaduto) si chiude
`applied` con `absent`, senza nessuna chiamata di revoca, quando lo
stato letto prima del cancello non ha la coppia e la revoca è l’unico
cambio della riga eseguita
([`seal_holds_but_revocation()`](https://ubesp-dctv.github.io/ubep.azure/reference/seal_holds_but_revocation.md)):
il sigillo del canale coincide con quello della riga con
`request_status` rimesso ad `active`, o con quello della riga com’è,
perché una revoca chiusa viene risigillata come `revoked` e al giro dopo
deve restare chiusa. Il sigillo copre istanza, progetto e nome utente,
quindi la coppia chiesta all’istanza è quella eseguita; il giro
controlla anche che il nome utente risolto sia quello del registro,
perché un account rinominato su Entra farebbe chiedere all’istanza un
nome mai eseguito. Mai su una coppia letta dal log. Solo col sigillo del
canale letto dal log, con l’utenza del canale configurata, e solo se il
canale ha sigillato la riga attiva almeno una volta
([`log_channel_seals()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_seals.md)):
una richiesta ritirata prima che la persona nascesse è sigillata senza
aver concesso niente, e il campo `applied_seal` da solo lo scrive anche
un import. La coppia si cerca senza guardare le maiuscole del nome
utente, come fa REDCap
([`round_present()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_present.md)).
Non si toglie e non si concede niente, e chi legge l’esito sapeva già
che l’accesso era stato concesso. La coppia ancora presente resta ferma:
la toglie IT a mano, e al giro dopo la revoca si chiude da sé. La revoca
di un altro referente che non gestisce il progetto aspetta il
proprietario come prima; approvata, arriva al cancello sui diritti di
chi l’ha scritta, e la coppia assente la chiude. Una revoca chiusa così
non passa la riga a nessuno: il cancello non ha fatto passare la
modifica di nessuno.

**Il nome della revoca e della concessione.** La revoca e la concessione
si mandano col nome utente che l’istanza tiene, letto dallo stato che il
giro ha già (`held_as()`), non con quello del registro: il modulo
pianifica su una chiave esatta (`Planner::planRevoke()`,
`Planner::planApply()`), mentre REDCap tiene gli utenti senza guardare
le maiuscole. Un account cambiato su Entra solo nelle maiuscole, con la
richiesta mandata come scritta nel registro, dava `noop` sull’istanza
per la revoca, e una riga chiusa in falso; per la concessione una
creazione che REDCap rifiuta o tiene due volte, e una riga in errore a
ogni giro (fino alla 0.25.0). Il registro tiene il nome di Entra. Se
l’istanza ne tenesse due che differiscono nelle maiuscole, va prima
quello scritto come nel registro. Una persona assente sotto ogni grafia
si crea col nome del registro. La rilettura di una revoca cerca
anch’essa la coppia senza maiuscole: se mostra ancora la persona, la
riga prende `TRASPORTO_SCRITTURA_NON_CONFERMATA`.

### Una persona da creare

Il giro chiude creando due righe: quella il cui verdetto è `absent`, e
dalla 0.22.0 quella in collisione a cui il referente ha risposto che si
tratta di un’altra persona (più sotto). Creare è l’unico atto che un
giro dopo non disfa: l’utenza esiste. Dalla 0.19.0 tre controlli stanno
prima della nascita, e non dopo; dalla 0.26.0 un quarto.

- **Validata prima di nascere.** La riga si giudica come la coppia che
  diventerà, con il nome che il giro sta per creare: una scadenza
  passata dà `DATO_SCADENZA_NON_VALIDA`, una seconda riga per la stessa
  coppia dà `DATO_COPPIA_DUPLICATA` sulla più giovane. Poi l’istanza
  prova l’assegnazione in simulazione, che risolve ruolo e gruppo senza
  scrivere: un ruolo o un gruppo inesistenti danno
  `DATO_RUOLO_INESISTENTE` o `DATO_DAG_INESISTENTE`. La riga che non
  passa prende il suo codice e l’utenza non nasce. Fino alla 0.18.0
  nasceva, partivano benvenuto e chiave, e l’errore arrivava al giro
  dopo, su una persona che ormai esisteva. La prova costa una chiamata
  in più per istanza e progetto con persone da creare, anche nei giri
  simulati.
- **Su un’istanza che non risponde aspetta con un codice.** La riga
  prende `transport_error` con il codice dell’istanza, come una coppia,
  invece di restare `pending` senza limite e senza codice; torna in coda
  a ogni giro.
- **Con la posta spenta non nasce.** La chiave esce per una strada sola,
  la posta. Con `UBEP_SCRITTURA=1` e `UBEP_POSTA` spenta il giro non
  crea nessuno: la riga resta in attesa, e nei giri in cui qualcuno
  sarebbe nato gli `errori` portano `TRASPORTO_CREAZIONE_SENZA_POSTA`.
- **Un nome che REDCap conosce non nasce**, dalla 0.26.0. Prima di
  decidere un verdetto che può creare (`absent` o `collision`, non
  revocata, con `applied_seal` vuoto) il giro chiede alle istanze di
  produzione, con una chiamata `accounts` per istanza e una lettura
  intera di `state`, quali dei nomi che potrebbe creare REDCap conosce,
  come account o come diritti su un progetto (passo 3b,
  [`round_known_names()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_known_names.md)).
  I nomi sono il composto, se libero su Entra, e i primi cinque suffissi
  liberi su Entra
  ([`upn_window()`](https://ubesp-dctv.github.io/ubep.azure/reference/upn_window.md)).
  Un composto libero su Entra e noto a REDCap è una collisione, e ogni
  proposta salta i nomi noti: chi lo ricevesse troverebbe i progetti del
  vecchio login. Se i cinque suffissi sono tutti noti la riga si ferma,
  e serve IT. I banchi non si chiedono mai (`banchi`, `"banco": true`
  nell’inventario). Una produzione che non risponde, al contratto 3, o
  che non ha nessuna coppia in `state` (`StateReader::read()` risponde
  vuoto anche quando la query fallisce; negli `errori` del giro
  `TRASPORTO_STATO_VUOTO`) ferma ogni riga così su
  `TRASPORTO_NOME_NON_VERIFICATO`, con il motivo dell’istanza negli
  `errori` del giro; la porta delle identità non scrive quelle righe,
  così una risposta già data resta valida e al giro dopo, con l’istanza
  su, la riga crea. Una produzione spenta ferma quindi le creazioni di
  tutta la flotta finché non torna. La creazione (passo 10 di
  [`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md))
  prende solo un nome chiesto e trovato sconosciuto in quel giro: una
  riga col sigillo importato e mai sigillata dal canale non crea, e
  resta su quel codice finché IT non svuota il campo. Le candidate si
  scelgono dal campo `applied_seal` e non dal sigillo del log: su una
  riga eseguita il campo si svuota solo se è ferma su
  `TRASPORTO_NOME_NON_VERIFICATO` (limite accettato). Un giro con sole
  righe candidate legge anche il log dei proprietari, così il messaggio
  arriva al referente e non solo a IT. Nella notte ordinaria nessuna
  riga è candidata e non si chiede niente.

L’account nasce sempre allo stesso modo: con il cambio della chiave
obbligatorio al primo accesso e senza licenze, in una sola chiamata a
Graph. Dalla 0.22.0 un test fallisce se una delle due cose cambia. Sul
primo e sulla chiamata unica conta anche il rapporto (§9, «Il primo
accesso, dal server»).

**Una creazione per nome, nello stesso giro.** Il nome è libero quando
il giro legge l’anagrafica e occupato appena il primo `POST` ha fatto
l’account. Fino alla 0.21.0 due righe che aspettavano lo stesso nome
facevano due `POST`, e il secondo arrivava su un nome ormai preso. Dalla
0.22.0 il giro manda ogni nome una volta sola, per la riga più vecchia
che lo aspetta
([`creation_shares()`](https://ubesp-dctv.github.io/ubep.azure/reference/creation_shares.md)).
L’età è il `record_id`, come per la coppia ripetuta, e non l’ordine in
cui l’export dà le righe. Le altre righe che aspettano lo stesso nome
sono una di due cose:

- **la stessa persona**, chiesta su un altro progetto: stesso nome,
  stesso cognome e stesso recapito, confrontati come li confronta la
  risoluzione. Condivide la creazione: un account, una chiave, che va al
  referente della riga più vecchia, e un benvenuto. Prende l’errore
  della creazione, se c’è, e al giro dopo trova l’account e diventa
  `created` come la prima;
- **un’altra persona con lo stesso nome**, o la stessa con un altro
  recapito, che niente nel giro distingue: aspetta, e al giro dopo trova
  l’account nuovo come omonimo, `ambiguous`, che decidono il referente e
  IT. Prendere subito il nome libero seguente farebbe un secondo account
  a chi forse ne ha già uno.

**La risposta a una collisione**, dalla 0.22.0. `collision` vuol dire
che il nome utente composto è di un account con nome o cognome diversi
da quelli della riga. Dalla 0.26.0 vuol dire anche che il nome composto,
libero su Entra, è noto a REDCap su un’istanza di produzione: il
messaggio lo dice, non manda a guardare nessun account in rubrica, e la
sola risposta è incollare la proposta. Se la persona è la stessa che
aveva quel nome, riceve un nome nuovo e non ritrova i progetti del
vecchio login, che restano sulle istanze finché IT non li toglie. Il
giro scrive in `username` la proposta, il nome col primo suffisso
libero, e ferma la riga su `DATO_IDENTITA_IN_COLLISIONE:<proposta>`; il
messaggio al proprietario nomina il nome occupato, porta la proposta su
una riga a sé e spiega le due risposte. Se l’account che c’è non è la
persona della riga, il referente incolla la proposta nel campo
`distinct_username` (*Another person: create this username*, visibile
solo su una collisione o quando è pieno), e il giro dopo crea l’account
con quel nome, come per una riga `absent`: la chiave al proprietario, il
benvenuto alla persona, e al giro successivo, quando la riga diventa
`created`, la mail di accesso. Se è la stessa persona il campo resta
vuoto, e si corregge la riga, o IT corregge l’account. Il canale non
lega mai una riga a un account esistente sulla parola del referente, e
gli omonimi, `ambiguous`, restano alla posta a IT. Quattro regole
tengono la risposta legata alla domanda:

- **il valore è la proposta, non una spunta.** Il giro lo confronta,
  senza maiuscole e senza spazi ai bordi, con la proposta che ha appena
  calcolato
  ([`collision_answered()`](https://ubesp-dctv.github.io/ubep.azure/reference/collision_answered.md)),
  e se non coincide non fa niente. Il nome creato è sempre la proposta
  del giro, libera per costruzione, mai il valore del campo. Se la
  proposta cambia, perché il nome è stato corretto, il suffisso è stato
  preso nel frattempo su Entra o è diventato noto a REDCap, la risposta
  non vale più: il dettaglio porta la proposta, quindi l’esito cambia e
  il messaggio riparte con quella nuova;
- **vale solo se scritta dopo la domanda.** La sua scrittura più recente
  nel log deve stare sopra quella della proposta in `username` da parte
  del canale
  ([`log_answer_stands()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_answer_stands.md)).
  Una risposta compilata alla nascita della riga, o importata già piena,
  non vale: per ridarla si svuota il campo, si salva e si incolla di
  nuovo, perché REDCap non registra una scrittura che lascia il valore
  com’è;
- **è un campo di intento.** Chi lo scrive è un autore della riga: se
  non è il proprietario, la riga aspetta l’approvazione del proprietario
  o di IT, il cancello giudica i diritti di chi ha risposto, e approvata
  ed eseguita la riga passa a lui, come per ogni modifica;
- **si legge solo su `collision`.** Su ogni altro verdetto il campo è
  ignorato, senza codice: dopo la creazione resta pieno, uguale allo
  UPN, come traccia della risposta, e un codice lo segnalerebbe per
  sempre.

Questa risposta vale per una richiesta che il canale non ha ancora
eseguito. Per una richiesta già eseguita (dalla 0.25.0) la mail di
collisione non propone nessun nome e rimanda a IT: scrivere un nome
diverso nella riga non crea un account, e il giro si ferma su
`TRASPORTO_IDENTITA_CAMBIATA`. Il messaggio dice il nome composto e
l’account di altri, che la richiesta è già eseguita e che un altro nome
scritto nella riga non cambia l’esito, e chiede di non modificare la
riga e di scrivere a IT, che verifica l’account su Entra. La riga è
eseguita per il sigillo che il giro crede (`seal_carried`), quello del
canale nel log con l’utenza configurata, altrimenti il campo: un sigillo
che il canale non ha scritto, con l’utenza configurata, la lascia fra le
righe mai eseguite e vale la mail di sempre.

Resta scoperto un caso, raro: il nome occupato passa a un’altra persona
fra la domanda e la risposta, cancellato e riusato in poche ore, con la
proposta invariata. La risposta vale allora per un account che il
referente non ha guardato.

### Un account disattivato

Fino alla 0.21.0 una corrispondenza su un account con `accountEnabled`
falso era `existing`: il giro concedeva il diritto e mandava alla
persona la mail di un accesso che non poteva usare. Dalla 0.22.0 è
`disabled`, con lo UPN dell’account in `username`, che è l’account da
riattivare. Solo il falso: un `accountEnabled` assente resta `existing`,
perché la spazzata lo chiede sempre e un valore che manca non è un
account disattivato.

- **La riga si ferma al cancello** su `TRASPORTO_ACCOUNT_DISATTIVATO`:
  nessuna istanza la tocca, nessuna mail di accesso parte, nessuno nasce
  al suo posto. È un codice `TRASPORTO_` perché niente nel registro può
  cambiare le cose: un account lo riattiva solo IT, mai il canale. La
  riga resta in coda.
- **La riga sta nella mail per giro del proprietario, con IT in copia**,
  e in quella a IT da solo quando il giro non ha un proprietario da
  dare, come per ogni riga senza proprietario. Compare una volta: nei
  giri dopo l’esito non cambia, e finché l’account resta disattivato non
  riparte niente. Il messaggio è nel gruppo «Serve un tuo intervento»,
  non dice che la riga torna in coda da sola, come per gli altri
  `TRASPORTO_`: dice che l’account è disattivato, di solito perché la
  persona non è mai entrata, e che una risposta lo fa riattivare da IT
  con una chiave nuova.
- **Una riga trattenuta resta `held`.** `identity` dice `disabled`, ma
  l’esito resta quello che chiede al proprietario di approvare la
  modifica, che è la prima cosa che deve sapere: la riga si ferma
  sull’account dopo l’approvazione.
- **Riattivato l’account**, il giro dopo lo trova `existing` e prosegue:
  se il diritto si crea, parte la mail di accesso.
- **Una revoca passa.** Togliere un diritto non chiede che la persona
  entri: fermata, lascerebbe il diritto in REDCap senza che il canale
  possa toglierlo.

Il canale non chiede permessi nuovi: `accountEnabled` era già nella
spazzata
([`directory_fields()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_fields.md)),
e la creazione resta l’unica scrittura su Graph. Il verdetto viene da
`accountEnabled` falso e da nient’altro, quindi non dice chi ha
disattivato l’account, se la regola sugli account mai usati o IT a mano;
e una riga `created` che diventa `disabled` perde quella memoria, e
riattivata torna `existing`.

### La mail per giro

Dalla 0.32.0 il referente non riceve più una mail d’esito per richiesta:
a ogni giro riceve **una mail** con tutte le sue richieste cambiate
([`mail_round_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_message.md),
una riga per richiesta con
[`mail_round_line()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_line.md)).
Il giro la compone per proprietario: `tolower(trimws())` dell’indirizzo,
quindi due grafie dello stesso indirizzo fanno una mail sola, spedita
alla prima grafia incontrata.

**Chi la riceve.** Il proprietario
([`mail_referent()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_referent.md)),
con `UBEP_POSTA_COPIA` (IT) in copia, se il giro ha per lui almeno una
riga `changed` o un accesso da girare alla persona che non ha né casella
né indirizzo esterno (vedi sotto, «La mail di accesso»). Le righe senza
proprietario vanno in una mail a IT da solo, senza copie, che lo dice
nell’oggetto («Senza proprietario, …») e nel TL;DR. Una mail con i soli
accessi da girare non trattiene nessuna riga.

**La forma.** Quella bilingue di
[`mail_frame()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_frame.md):
oggetto, saluto «Ciao // Hi (English below)», TL;DR, corpo italiano,
inglese fra `=== ENGLISH START ===` e `=== ENGLISH END ===`, frase «Per
domande rispondi a questa mail: arriva a IT.», chiusura. L’oggetto ha
tre forme, secondo i gruppi: «\[REDCap\] Serve un tuo intervento: 2
richieste su 91 // Action needed: 2 requests of 91» se c’è almeno una
riga nel primo gruppo; «\[REDCap\] In corso: …» se non ce n’è e almeno
una è in corso; «\[REDCap\] Fatto: …» se sono tutte fatte. Il TL;DR dice
quando è stato il giro (ora italiana; `at`, che
[`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md)
passa a
[`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md),
serve anche quando nessuna riga è cambiata, e senza `at` il primo
`outcome_at` non vuoto), quante richieste, quante chiedono un intervento
e quante chiavi arrivano nella mail a parte.

**I tre gruppi.** «Serve un tuo intervento»: il testo chiede qualcosa al
referente (correggere la riga, incollare un sigillo o un nome utente
proposto, rispondere per far riattivare un account, scrivere a IT,
avvisare una persona senza casella). «In corso»: l’azione è del canale o
di IT (account creato e accesso al prossimo giro, errore di trasporto
che il canale riprova da solo). «Fatto»: la riga è eseguita. Dentro un
gruppo l’ordine è server, progetto, cognome, nome. Ogni riga comincia
con «Richiesta N: Nome Cognome, server progetto PID, ruolo: che cosa è
successo», e N serve a ritrovarla nel registro.

**Che cosa non c’è più nella mail.** I codici `DATO_`, `TRASPORTO_`,
`POSTA_`, `SIGILLO_`, il vocabolo grezzo dell’esito fra parentesi
(`(pending)`), le righe «Dettaglio», «Letto sull’istanza», «Nome utente
risolto» e «Stato richiesto», la riga «Account» della 0.31.1 (la sua
informazione è ora nella frase della riga: «account creato», «l’account
c’era già, quindi nessuna chiave») e il paragrafo sui prefissi. Il
registro li conserva tutti, in `outcome_detail`, e la WI li spiega: per
capire che cosa è successo a una riga si legge il registro, non la mail.
La frase «L’account c’era già, quindi nessuna chiave» esce solo se
l’identità della riga è `existing` e la riga, nel registro letto
all’inizio del giro, non aveva esito (vuoto o `NA`): una riga il cui
account l’ha creato il canale in un giro precedente ha identità
`existing` anche lei, e la frase direbbe il falso a chi la chiave l’ha
già ricevuta.

**Il contratto «manda prima, scrivi dopo» sale di un livello.** Le righe
di un proprietario si scrivono nel registro se e solo se la sua mail per
giro è partita; IT in copia è nello stesso invio. Una mail che non parte
trattiene tutte le sue righe e solo quelle, ognuna conta in
`posta_fallite`, e gli `errori` della mail entrano nel record una volta
per ogni riga trattenuta: il record conserva la scala per riga, come
quando, fino alla 0.31, partiva una mail d’esito per richiesta.
`posta_partite` conta le righe annunciate. Nessuna colonna nuova nel
record: l’allarme `ubep-canale-record-incompleto` conta le colonne, e
una colonna nuova chiederebbe un passo su Azure Monitor prima del
rilascio (§5). Quante mail partono a ogni giro lo verifica un test sul
`mailer` finto, non la telemetria.

**L’ordine di partenza.** Le mail per giro, poi i benvenuti, poi le mail
delle chiavi, poi le mail di accesso: come fino alla 0.31 la chiave
partiva dopo esito e benvenuto. Con `redirect_to` e `dry_run` vale
quello che valeva: tutto all’indirizzo di prova, con `[PROVA]` in testa,
senza copie.

### La mail delle chiavi

Una per giro e per proprietario, solo se nel giro nascono account da
righe di cui è proprietario
([`mail_keys_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_keys_message.md),
in
[`creation_shares()`](https://ubesp-dctv.github.io/ubep.azure/reference/creation_shares.md)
la riga più vecchia della persona decide a chi va). **Nessuno in
copia**, nemmeno IT: una mail con le chiavi non deve avere accanto ciò
che le rende spendibili. Porta, per ogni persona, nome e cognome, nome
utente, chiave e data del primo accesso, e niente altro: né server, né
progetto, né ruolo, né numero di richiesta. Una chiave la cui riga non
ha proprietario non va a nessuno, e si conta come prima
(`credenziali_perse`).

Le istruzioni al referente sono quelle della 0.28.0, per più persone:
scrivere a ciascuno una mail nuova, all’indirizzo che il referente
conosce, e non inoltrare questa; se i due indirizzi differiscono, non
consegnare la chiave e rispondere senza chiavi. Il testo pronto per la
persona è
[`mail_credential_ready_text()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_credential_ready_text.md).
**Fino a tre persone** la mail ha per ciascuna il testo già compilato,
sotto una riga con nome e nome utente; **da quattro in su** ha il testo
una sola volta, con `<<NOME>>` e `<<CHIAVE>>` (in inglese `<<NAME>>` e
`<<KEY>>`) al posto di nome e chiave, e sotto l’elenco, una persona per
riga: nome e cognome, nome utente, chiave, data. La soglia è stata
approvata il 2026-12-21: con 91 persone i testi compilati sarebbero
oltre 50.000 parole. L’oggetto dice quante chiavi ci sono («\[REDCap\]
Chiavi d’ingresso da consegnare: 3 // Sign-in keys to hand over: 3»).
Come la mail della chiave fino alla 0.31, non trattiene nessuna riga, e
se non parte le sue chiavi sono perse: un `POSTA_CREDENZIALE_PERSA` per
chiave, contate in `credenziali_perse` (§6, «Credenziale persa»).

La mail delle chiavi va alla grafia dell’indirizzo del proprietario che
porta la sua prima nascita del giro, che può non essere quella a cui è
andata la mail per giro: le due grafie sono lo stesso proprietario,
`tolower(trimws())`.

### La mail di accesso

Dalla 0.21.0 la persona sa quando ha l’accesso. Prima il canale le
scriveva solo alla creazione dell’account, con un benvenuto che
prometteva l’accesso «entro quattro ore» e poi niente; chi aveva già un
account e veniva messo in un progetto nuovo non riceveva niente.

**Parte quando il giro concede il diritto**, cioè per l’azione `creato`
di
[`provisioning_diff()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_diff.md):
in REDCap il diritto prima non c’era e ora c’è, e la rilettura ha
confermato la scrittura
([`round_write_confirmed()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_write_confirmed.md),
riga `applied`). Non c’è memoria di che cosa è già stato mandato: la
regola basta a decidere, e i quattro casi che ne escono sono voluti:

- un banco riacceso trova il diritto al suo posto, la coppia è `noop` e
  **nessuna mail** parte, anche se la riga torna `applied`;
- la riattivazione dopo una revoca è un `creato`: **la mail parte**;
- se qualcuno toglie a mano l’utente da REDCap e il canale lo rimette,
  la mail parte di nuovo;
- chi aveva già l’accesso, dato a mano prima della riga: coppia `noop`,
  nessuna mail.

**Non parte** per un diritto aggiornato (`aggiornato`: ruolo, gruppo,
scadenza), per le revoche, per `settled`, `already_gone` e `withdrawn`,
in un giro simulato (che non scrive) e con la posta spenta.

**Non parte mai per una concessione che la rilettura non conferma.** La
riga prende `transport_error` con `TRASPORTO_SCRITTURA_NON_CONFERMATA` e
la mail non parte; il giro dopo, se il diritto c’è, trova la coppia a
posto (`noop`) e non ha niente da mandare. Non si conta in
`accessi_persi`, perché nessun invio è fallito: la persona non viene
avvisata, e lo dice solo quel codice sulla riga.

**Lo stesso per una scrittura senza risposta.** Dalla 0.26.0 ogni
chiamata al modulo ha un tempo massimo
([`module_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_timeouts.md)):
cinque minuti in tutto e, per connettersi, trenta secondi nella 0.26.0 e
dieci dalla 0.27.0. Una scrittura che lo supera, o la cui rilettura
fallisce (`TRASPORTO_RILETTURA_FALLITA`), può essere arrivata: la riga
prende `transport_error`, con `TRASPORTO_NON_RAGGIUNGIBILE` per il tempo
scaduto, resta senza sigillo, e il giro dopo rilegge la coppia. Se il
diritto c’è è un `noop`: la riga chiude `applied`, niente viene scritto
due volte, e la mail di accesso non parte. Un’istanza appesa costa al
giro al più due attese, una al passo 3b e una al passo 5; una che
risponde alle letture e non alle scritture, un’attesa per lotto.

Dalla 0.27.0 anche il registro, Graph e il servizio di posta hanno un
tempo massimo: un minuto per chiamata, dieci secondi per connettersi
([`register_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_timeouts.md),
[`directory_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_timeouts.md),
[`mail_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_timeouts.md)).
Un tempo scaduto dà il codice che la stessa porta dava per una rete giù.
Su una scrittura nel registro la risposta può essere ciò che si è perso:
il codice va in `errori` e suona `ubep-canale-esiti-non-scritti`, sia
che l’esito sia arrivato sia che no; se non è arrivato, il giro dopo
rimanda anche la mail per giro. Il giro non concede due volte, perché
ciò che il registro riceve lo ricalcola dallo stato delle istanze. Un
registro appeso dopo la lettura delle righe costa al giro al più nove
attese, più una per ogni riga il cui log si legge da solo.

**Va alla persona, e a nessun altro**: niente copia al referente, niente
copia a IT. Con un recapito esterno va a `contact_email`; con un
indirizzo vuoto la mail è persa, come per il benvenuto. Con un recapito
interno, cioè lo UPN per la decisione 12, no: per molti account lo UPN
non ha una casella, Exchange Online rifiuta con «550 5.4.1 Recipient
address rejected: Access denied», e da quel momento SendGrid mette
l’indirizzo in soppressione e scarta in silenzio ogni invio successivo,
anche dopo che la persona ha ricevuto una casella, mentre risponde 202 e
`accessi_recapitati` sale. La mail di un recapito interno va a due
candidati, letti dalla spazzata che il giro ha già fatto, senza chiamate
nuove a Graph
([`directory_mailboxes()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_mailboxes.md),
[`mail_access_recipients()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_access_recipients.md)):
la casella dell’account, il campo `mail` se non è vuoto (lo UPN da solo
non conta); il primo indirizzo esterno, cioè il primo di `otherMails`
fuori dal dominio, altrimenti `officeLocation`; ciascuno letto con
[`directory_address()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_address.md),
che toglie gli spazi (anche quello non separabile), le parentesi, il
`mailto:` in testa, virgola, punto e virgola e punto in coda, le
virgolette solo a coppie attorno all’intero valore, e niente che possa
farne un altro indirizzo; lo tiene, in minuscolo, solo se ha la forma
stretta di un indirizzo (il campo è testo libero, scritto dal flusso
storico com’era nel foglio), e fuori dal dominio. Con tutti e due il
messaggio è uno solo con due destinatari, lo stesso indirizzo una volta
sola; con uno solo va a quello. Senza nessuno dei due la mail alla
persona non parte: l’accesso va **girato al proprietario** come riga
della sua mail per giro, nel gruppo «Serve un tuo intervento» («accesso
concesso, ma il suo account non ha una casella di posta, e la mail di
accesso non può partire. Avvisa tu la persona: …», con l’indirizzo di
REDCap e l’ultimo giorno), così la mail per giro ha bisogno di `hosts`,
come questa; senza proprietario la riga va nella mail a
`UBEP_POSTA_COPIA` da solo. Il relay conta in `accessi_*`, non in
`posta_partite`. Se il servizio di posta rifiuta il messaggio ai due
destinatari (basta un indirizzo che non accetta per rifiutare tutta la
richiesta), il giro lo ritenta alla sola casella, il destinatario che lo
riceveva prima; i due tentativi contano come un messaggio, recapitato o
perso. Solo su un rifiuto del servizio (`TRASPORTO_POSTA_RIFIUTATA`): un
trasporto che non risponde può essere caduto dopo che il servizio ha
preso il messaggio, e un secondo invio lo recapiterebbe due volte; e mai
con `UBEP_POSTA_A`, dove l’unico destinatario era l’indirizzo di prova.
Una riga di cui il giro non ha letto gli indirizzi dell’account perde la
mail, come una riga senza indirizzo, invece di mandarla al proprietario
con una frase che nessuno ha verificato. Il dirottamento e la prova a
secco valgono come per gli altri messaggi. Dalla 0.32.0 l’oggetto è
«\[REDCap\] Hai accesso al progetto su // You have access to project on
» (fino alla 0.31.1 era
`Accesso a REDCap / REDCap access: <istanza>, progetto <PID>`); il
corpo, nella forma bilingue di
[`mail_frame()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_frame.md)
(italiano, poi inglese fra `=== ENGLISH START ===` e
`=== ENGLISH END ===`), in testo semplice, dice:

- su quale istanza e a quale indirizzo si apre REDCap (la riga manca se
  l’indirizzo non si conosce, come nel benvenuto);
- il numero del progetto, il ruolo, il gruppo se la riga ne ha uno; non
  il titolo, che il canale non conosce;
- l’**ultimo giorno di accesso**, preso da `expiration` del registro e
  non da `applied_as`, perché in REDCap la scadenza è salvata il giorno
  dopo; senza scadenza lo dice;
- chi risponde del progetto, il proprietario della riga, e la frase dei
  contatti del benvenuto (scrivere prima al referente, poi a IT);
- nessun segreto.

Una persona nuova riceve di norma due mail in due passi, il benvenuto e
poi quella di accesso; se capitassero nello stesso giro partono tutte e
due, prima il benvenuto.

**Se non parte, non si ritenta**, come il benvenuto e la chiave: il
diritto c’è comunque, il giro dopo trova la coppia a posto e non ha
niente da rimandare. Il fallimento esce come `POSTA_ACCESSO_PERSA` negli
`errori`, si conta in `accessi_persi` (i riusciti in
`accessi_recapitati`) e non trattiene la riga. Che cosa fare quando
suona è nel §6.

### Verificare che il progetto sia ancora quello che il canale si aspetta

[`compare_dictionary()`](https://ubesp-dctv.github.io/ubep.azure/reference/compare_dictionary.md)
rilegge il dizionario dal progetto vivo e lo confronta con quello
impacchettato. I due nascono identici; la domanda è se lo siano ancora
dopo un import che ha perso un campo, una modifica a mano sul form, o un
tipo allentato per far passare una validazione.

Sette codici, e nessuno è cosmetico:

| Codice | Che cosa è successo | Perché conta |
|----|----|----|
| campo assente | un campo del dizionario non c’è più | la richiesta perde quel campo senza dirlo |
| campo in più | c’è un campo che il dizionario non prevede | non rompe niente, ed è la prova diretta che qualcuno ha modificato il form a mano |
| tipo diverso | il tipo del campo è cambiato | uno stato di richiesta diventato testo libero trasforma un refuso in una richiesta di concedere ciò che qualcuno ha chiesto di revocare |
| scelte diverse | stesso tipo, valori ammessi diversi | il valore che revoca può non esserci più |
| readonly caduto | la marca di sola lettura non c’è più | chi compila può scrivere un esito che nessuno ha prodotto |
| colonna assente | manca una colonna del dizionario stesso | il dizionario è illeggibile, e senza questo codice risulterebbe conforme invece che illeggibile |
| scelte non confrontate | l’elenco delle istanze non è stato fornito | le scelte di quel campo sono la flotta, non lo schema: senza l’elenco se ne può giudicare solo la forma, e un confronto che non ha potuto guardare non deve restituire un verde |

**Un import riuscito non basta**, ed è il punto della sezione. Nessuno
di quei difetti solleva da nessun’altra parte: la lettura di una riga
tratta una colonna assente come «non impostato» invece che come errore,
e il canale ignora i campi che non conosce. Sono entrambi comportamenti
corretti, e sono anche la ragione per cui la deriva qui è silenziosa. Il
confronto è l’unica cosa che guarda.

Il codice sulla colonna assente merita una riga in più: senza di lui un
dizionario a cui manca una colonna verrebbe letto come conforme, perché
non ci sarebbe niente da confrontare e «nessuna differenza» è la
risposta che si dà quando non si è guardato niente.

Il settimo dice una cosa diversa dagli altri sei: non riporta una
deriva, riporta un **limite del giudizio**. Le scelte di quel campo sono
l’elenco delle istanze, cioè un dato che cambia quando cambia la flotta
e non quando cambia il contratto, e che per questo non vive nel
pacchetto — il pacchetto ne porta un modello con quella cella vuota, e
chi confronta fornisce l’elenco. Chi lo fornisce riceve il confronto per
intero; chi non lo fornisce riceve un giudizio parziale che si dichiara
tale, invece di un verde che non ha guardato.

Il modello, di suo, non è importabile: REDCap rifiuta un campo a scelta
singola che non ha scelte. È voluto, ed è ciò che impedisce di
importarlo per sbaglio al posto del dizionario vero.

## 5. Gli allarmi

**Le regole attive hanno tutte la risoluzione automatica**, e sono
divise in due famiglie che non si parlano: quelle **dell’osservatore** e
quelle **del canale**. Il loro elenco, con nomi, gravità e finestre, è
nel foglio dei parametri di esercizio, e il numero non si scrive qui
perché cambia a ogni rilascio che ne aggiunge una. La 0.21.0 ne aggiunge
due al canale, `ubep-canale-accesso-perso` e
`ubep-canale-scrittura-non-registrata`; la prima si attiva al passo 5
del rilascio (più sotto). La divisione non è organizzativa ma tecnica —
le due lavorazioni scrivono in **due tabelle diverse**, e una regola non
può leggere la tabella dell’altra. Chi cerca il perché di una regola
mancante deve guardare prima di tutto quale tabella potrebbe leggerla.

La **gravità** dice la famiglia del problema, non chi lo ha trovato:

- **gravità 1 — «non possiamo più vedere» o «non sta lavorando»**: la
  lavorazione non ha lasciato nessun record; il record c’è ma non porta
  le colonne che deve; l’ultimo giro si è fermato prima di agire;
  un’utenza è nata e la sua credenziale non è arrivata a nessuno;
- **gravità 2 — «abbiamo trovato un problema»**: una o più istanze non
  si sono lasciate leggere; un’istanza non è in stato collaudato; la
  superficie di un’istanza è cambiata; le liste di indirizzi sono
  cambiate o divergono; gli esiti sono stati calcolati e non scritti;
  una notifica non è stata recapitata; un’utenza è nata e il benvenuto
  non è arrivato alla persona; una persona ha l’accesso e la mail che lo
  dice non è partita; un accesso perso (`ubep-canale-accesso-perso`,
  0.21.0); una scrittura del giro che il log di REDCap non ha registrato
  (`ubep-canale-scrittura-non-registrata`, 0.21.0).

I nomi esatti, le gravità e le finestre stanno nel foglio dei parametri.

### Le finestre sono diverse, e devono esserlo

L’osservatore gira una volta al giorno e le sue regole guardano indietro
**due giorni**. Il canale gira ogni quattro ore, e le sue guardano
indietro **cinque**, dentro una finestra di sei: la finestra deve
contenere il periodo che la query interroga, o la regola scatta sempre.

### Una regola vede solo ciò che la sua lavorazione interroga

Il canale interroga **solo le istanze che hanno righe nel registro**,
quindi il suo contatore delle istanze irraggiungibili conta quelle, non
la flotta servita. Con un registro che nomina una sola istanza, la
regola tace sulle altre anche se sono spente — ed è corretto così:
un’istanza che nessuno ha chiesto non è un guasto. Chi vuole sapere se
la flotta è viva guarda l’osservatore, che le legge tutte.

Questa asimmetria è costata un guasto vero, ed è la ragione per cui la
quinta regola del canale esiste: cinque giri di fila hanno perso l’unica
istanza con righe nel registro senza che nessuna delle quattro regole di
allora si accorgesse di niente. Non ne avevano motivo — «non ho
raggiunto l’istanza» non è un errore del giro, è il suo **esito**, e
finiva in un campo che nessuna regola guardava.

### I banchi spenti non fanno scattare la regola sulle irraggiungibili

I **banchi** sono istanze di prova, spente di norma e accese al bisogno.
Stanno fra le istanze col modulo dell’inventario, perché quando sono
accese vanno lette, ma la loro voce porta `"banco": true`. Contati con
le altre, terrebbero rossa ogni giorno la regola dell’osservatore sulle
istanze irraggiungibili, e una regola sempre rossa non la guarda più
nessuno.

Per questo il record dell’osservatore porta due campi accanto a
`irraggiungibili`, che resta com’era: `irraggiungibili_produzione`, che
non conta i banchi, e `irraggiungibili_nomi`, che elenca tutte le
irraggiungibili, banchi compresi. **La regola guarda
`irraggiungibili_produzione`**, quindi un banco marcato non la fa
scattare. Un campo `banco` assente, o con un valore che non sia
esattamente `true`, vale produzione: un’istanza esce dall’allarme solo
se qualcuno l’ha marcata. Un banco spento resta invece un buco di
copertura, e `flotta_a_una_major` resta falso: potrebbe stare su
un’altra major.

**La garanzia vale per quella regola sola, e solo finché almeno
un’istanza col modulo risponde.** Se le istanze col modulo sono tutte
banchi e sono tutte spente, l’osservatore non legge niente:
`letture_riuscite` è zero e `tutti_collaudati` è falso, perché un giro
che non ha visto nessun cancello non ne ha visto uno buono. Suonano
allora la regola sull’assenza, a gravità 1, e quella sul cancello, a
gravità 2, e restano rosse finché i banchi restano spenti. Marcare i
banchi non le spegne, e non deve: in quel caso l’osservatore non vede
nessuna istanza, che è ciò che la gravità 1 dice. Misurato il
2026-08-20, con i soli banchi agganciati e tutti spenti: il cancello è
scattato mezz’ora dopo il giro, l’assenza due ore dopo. Il rosso fisso
sparisce quando fra le istanze col modulo c’è almeno un’istanza di
produzione, e risponde.

Il rilascio segue l’ordine della sezione sulla regola di raccolta, più
sotto: **prima** le due colonne nella tabella dell’osservatore e nella
sua regola di raccolta, perché le colonne che la regola non conosce
vengono scartate in silenzio; **poi** il pacchetto e la copia della
lavorazione in `/opt`, in quest’ordine, perché la lavorazione nuova
passa un argomento che il pacchetto vecchio non conosce; **per ultime**,
nella stessa finestra e dopo aver visto arrivare un record che porta
`irraggiungibili_produzione` con un valore, la regola d’allarme e quella
sul record incompleto. Aggiornata prima, la regola d’allarme leggerebbe
una colonna vuota, e in KQL un confronto su un valore nullo è falso e
non un errore: tacerebbe anche con una produzione spenta.

La regola sul record incompleto elenca per nome le colonne che pretende,
e `irraggiungibili_produzione` va aggiunta all’elenco. Finché la regola
d’allarme guardava `irraggiungibili`, un campo che la lavorazione scrive
da sempre, non serviva; spostata sulla colonna nuova, guarda un campo
che nessuna regola sorveglia. Se la colonna tornasse vuota, per un
ritorno indietro di pacchetto e lavorazione o per una regola di raccolta
riapplicata dalla definizione di prima, il record resterebbe accettato,
`irraggiungibili` continuerebbe a essere scritto, e un’istanza di
produzione spenta non farebbe scattare niente. È il passo che la regola
sul record incompleto del canale ha fatto con le colonne della posta,
col rilascio della 0.12.0.

### La forma della query, e perché è quella

Ogni regola prende **l’ultima osservazione** e la giudica:
`top 1 by TimeGenerated desc` **prima** dei filtri, non un filtro su una
finestra temporale.

La differenza non è di stile. Una query nella forma «è successo qualcosa
di brutto nelle ultime ventiquattr’ore?» resta vera per ventiquattr’ore,
perché i record sono immutabili: un guasto riparato in cinque minuti
tiene la regola rossa per un giorno intero. La forma giusta è «l’ultima
osservazione com’è andata?», che torna verde appena atterra una run
buona.

Questa è anche la ragione per cui una regola sola con quattro rami in
`or` è stata ritirata: spezzarla in quattro senza rimediare prima la
finestra avrebbe fatto ereditare a tutte e quattro il rosso appiccicoso,
moltiplicando le notifiche invece di dividerle.

### La regola di raccolta impara le colonne prima che il pacchetto le emetta

Vale ogni volta che il record del giro guadagna un campo, e non dà
errore se lo si sbaglia — dà silenzio. L’API d’ingestione **scarta senza
dirlo** ogni colonna che la regola di raccolta non conosce. Rilasciare
il pacchetto prima e aggiornare la regola dopo non produce un errore:
produce colonne vuote, e quindi allarmi che sorvegliano un campo mai
scritto — regole che non possono scattare, installate nella convinzione
che stiano guardando qualcosa.

Quindi l’ordine è: **prima la regola di raccolta, poi il pacchetto, poi
gli allarmi nuovi**. E una regola d’allarme che verifica quali colonne
il record porta va aggiornata nella **stessa finestra** del rilascio, o
scatterebbe su un record perfettamente sano.

Per il **dizionario del progetto** il vincolo d’ordine è lo stesso, ma
guardare i soli campi non basta a decidere se serva l’atto unico, e la
distinzione è costata una finestra di canale fermo il 2026-09-01.

Sui **campi** l’asimmetria è reale e mite: un campo che il pacchetto si
aspetta e il progetto non ha **ferma** il giro
(`DIZIONARIO_CAMPO_ASSENTE`), mentre uno che il progetto ha e il
pacchetto non conosce è **tollerato** (`DIZIONARIO_CAMPO_IN_PIU`). Da
soli, quei due direbbero che basta importare prima e installare dopo.

Sulle **scelte di un campo codificato** non c’è nessuna asimmetria:
`DIZIONARIO_SCELTE_DIVERSE` **ferma il giro in tutti e due i versi**,
perché una scelta in più da un lato e una in meno dall’altro sono la
stessa differenza vista da due parti. Quindi:

- una modifica che aggiunge **solo campi** si può fare in due tempi;
- una che tocca **una parola di un vocabolario** — cioè le scelte di
  `outcome`, `identity`, `request_status`, `seal_state` — vuole l’**atto
  unico**: import e installazione nella stessa finestra, con il giro
  fermo in mezzo.

La 0.14.0 sembrava del primo tipo perché aggiunge tre campi, ed era del
secondo: aggiungeva anche `held` alle scelte di `outcome`. Il giro si è
fermato su `DIZIONARIO_DERIVATO` fra i due gesti, come doveva.

**E `server` non è un vocabolario del pacchetto, è la flotta.** Le sue
scelte si generano da `instances`, e la lavorazione passa lì **l’intera
flotta** dell’inventario, non le sole istanze col modulo. Un dizionario
generato con le tre servite supera il controllo dei campi e ferma il
giro su `DIZIONARIO_SCELTE_DIVERSE:server` — misurato lo stesso giorno,
generandolo sbagliato.

### Due domande diverse decidono la forma di un rilascio

Vanno fatte separatamente, perché fino al 2026-09-01 avevano sempre
risposto insieme:

- **tocca lo schema?** Allora serve l’atto unico: import del dizionario
  e installazione nella stessa finestra, con il giro fermo in mezzo.
- **cambia la firma di ciò che la lavorazione chiama?** Allora i gesti
  sono **due**, e la lavorazione in `/opt` va ricopiata insieme al
  pacchetto.

La 0.13.0 ha risposto **no** alla prima e **sì** alla seconda: nessun
dizionario da importare, ma
[`round_record()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_record.md)
aveva preso un terzo argomento obbligatorio, e un pacchetto nuovo con la
lavorazione vecchia muore su `argument "posta" is missing` — cioè il
giro non ritorna, non lascia record, e l’allarme sull’assenza suona a
gravità 1.

La 0.18.0 risponde **no** a tutte e due: nessun dizionario da importare,
e la lavorazione chiama il pacchetto come prima, perché passa già al
giro la mappa delle istanze da cui il benvenuto prende l’indirizzo. La
copia in `/opt` resta com’è. Ma il record del giro guadagna due colonne,
`benvenuti_recapitati` e `benvenuti_persi`, quindi l’ordine è quello
della sezione sopra: **prima** le due colonne nella tabella del canale e
nella sua regola di raccolta, **poi** il pacchetto, **per ultime**, dopo
aver visto arrivare un record che le porta con un valore, la regola
d’allarme nuova sul benvenuto perso e quella sul record incompleto, che
elenca le colonne per nome e deve guadagnare anche queste due.
Aggiornata prima del pacchetto, la seconda scatterebbe su ogni record
sano.

La 0.19.0 risponde **no** a tutte e due e non porta colonne nuove nel
record del giro: il pacchetto nuovo gira anche con la lavorazione
vecchia, perché `approvers` ha un valore predefinito. Cambiano però due
cose fuori dal pacchetto. La lavorazione nuova passa `approvers`, e
serve per l’approvazione di IT: la copia in `/opt` va sostituita dopo
aver scritto `UBEP_APPROVATORI_IT` nell’ambiente dell’unità. E cambiano
la logica di visualizzazione e le note di `seal_state` e `approved_seal`
nel dizionario: il confronto non legge né l’una né le altre, quindi
l’import del dizionario sul registro può venire prima o dopo
l’installazione senza che il registro vivo derivi, ma finché non arriva
una riga trattenuta mai eseguita non ha il campo dove incollare
l’approvazione. Al primo giro dopo l’installazione ogni riga trattenuta
cambia dettaglio, che ora porta il sigillo, e il suo creatore riceve un
messaggio.

La 0.21.0 risponde **sì** a tutte e due le domande, e porta due colonne
nuove nel record del giro. Il rilascio è in cinque passi, nell’ordine:

1.  **Il campo `owned_by` sul registro.** Tocca lo schema con un campo
    solo, quindi due tempi e non l’atto unico: il campo si aggiunge
    **prima** del pacchetto. La 0.20.1 lo tollera
    (`DIZIONARIO_CAMPO_IN_PIU`) e continua a girare; la 0.21.0 senza il
    campo si ferma (`DIZIONARIO_CAMPO_ASSENTE`). La riga del dizionario
    è quella impacchettata (`request_register`, sezione vuota dopo
    `requested_by`, testo, etichetta *Row owner*, `@READONLY`, visibile
    quando non è vuoto). Nello stesso momento si aggiornano sul registro
    le note di `seal_state` e `approved_seal`, che ora parlano del
    referente della riga e non del creatore:
    [`compare_dictionary()`](https://ubesp-dctv.github.io/ubep.azure/reference/compare_dictionary.md)
    non confronta le note, quindi non fermano il giro, ma restano a dire
    una cosa non più vera.
2.  **Le due colonne `accessi_recapitati` e `accessi_persi`** nella
    tabella `UbepCanale_CL` e nella sua regola di raccolta, come nella
    0.18.0 con `benvenuti_recapitati` e `benvenuti_persi`.
3.  **L’ambiente e il pacchetto.** `UBEP_CANALE_UTENTE` nell’ambiente
    delle unità del canale e del rapporto, e, con la posta accesa,
    `UBEP_POSTA_COPIA` nel canale, che prima era facoltativa (§8); poi
    il pacchetto, e le copie nuove di `dev/runner-canale.R` e
    `dev/runner-rapporto.R` in `/opt`, insieme. Cambia la firma di ciò
    che le lavorazioni chiamano: il giro e il rapporto ricevono l’utenza
    del canale (`channel_account`). Una lavorazione nuova senza la
    variabile non parte e lo dice. Una lavorazione vecchia col pacchetto
    nuovo gira, ma senza utenza nessuna riga passa e il giro non scrive
    `owned_by`.
4.  **Il primo giro a mano**, per vedere che il campo si riempie sulle
    righe esistenti, che il registro non si ferma, che il record porta
    le colonne nuove. Al primo giro ogni riga riceve `owned_by`, con il
    nome del suo creatore (§4), e nessuna riga risulta cambiata:
    `owned_by` sta fuori dal sigillo.
5.  **Per ultime**, dopo aver visto arrivare un record che porta le
    colonne nuove con un valore, la regola d’allarme su
    `accessi_persi > 0` e quella sul record incompleto, che elenca le
    colonne per nome e deve guadagnare anche queste due. Aggiornate
    prima, la regola sul record incompleto scatterebbe su ogni record
    sano, e quella su `accessi_persi > 0` tacerebbe: su una colonna
    vuota il confronto è falso, non un errore.

La 0.22.0 risponde **sì** alla prima e **no** alla seconda, e non porta
colonne nuove nel record del giro. Tocca lo schema con una parola di un
vocabolario, `disabled` fra le scelte di `identity`, e con un campo,
`distinct_username`: il dizionario passa a 22 campi, e serve l’atto
unico. La riga del campo è quella impacchettata (`request_register`,
subito dopo `identity`, testo con la validazione `email`, etichetta
*Another person: create this username*, senza `@READONLY` perché lo
scrive il referente, visibile su una collisione o quando è pieno). Il
pacchetto nuovo sul dizionario vecchio si ferma su
`DIZIONARIO_CAMPO_ASSENTE` e `DIZIONARIO_SCELTE_DIVERSE`, il pacchetto
vecchio sul dizionario nuovo su `DIZIONARIO_SCELTE_DIVERSE` per
`identity`: in tutti e due gli ordini il giro resta fermo finché le due
cose non sono fatte, e non concede niente. Le lavorazioni chiamano il
pacchetto come prima, e le copie in `/opt` restano come sono. Al primo
giro dopo l’installazione:

- ogni riga attiva il cui account è disattivato, comprese quelle
  `applied` e salvo quelle `held`, diventa `disabled` e
  `transport_error` con `TRASPORTO_ACCOUNT_DISATTIVATO`, e il suo esito
  parte una volta, al proprietario con IT in copia: IT va avvisata prima
  del rilascio. Le revoche su quegli account passano;
- ogni riga ferma su una collisione cambia dettaglio, che ora porta la
  proposta, e il suo proprietario riceve di nuovo il messaggio, con le
  due risposte;
- nessun sigillo si muove: il campo nuovo è vuoto dappertutto, e vuoto
  non entra nel sigillo (§4).

Il ritorno alla 0.21.0 è un atto unico anche lui, con il dizionario di
prima. Sulla 0.21.0 un account disattivato torna `existing`: le righe
ferme su `TRASPORTO_ACCOUNT_DISATTIVATO` vengono concesse, e le loro
persone ricevono la mail di un accesso che non possono usare. Una riga
nata da una collisione con la risposta è sigillata con la risposta
dentro, e la 0.21.0 sigilla senza: la riga risulta cambiata senza
autori, e aspetta il suo proprietario. Il dizionario di prima toglie
`distinct_username` e la scelta `disabled` alle righe che li portano: la
0.21.0 riscrive il verdetto da sé al primo giro, e una risposta a una
collisione va data di nuovo se si torna alla 0.22.0.

### La regola ritirata è disattivata, non cancellata

La vecchia regola a quattro rami è ancora nella sottoscrizione,
disattivata, con la descrizione che spiega perché è stata sostituita. Va
lasciata dov’è: cancellarla toglierebbe quella spiegazione. Il ritorno
indietro è una modifica che la riabilita.

## 6. Che cosa fare quando suona

Una voce per regola, con la prima cosa da guardare. Le regole sono
nominate per contenuto; i nomi stanno nel foglio dei parametri.

**Nessun record (gravità 1).** La lavorazione non è partita, o è morta
prima di emettere. Guardare lo stato dell’unità di sistema e i suoi log
sulla macchina del perimetro. Se l’unità è partita e ha fallito,
l’errore è quasi sempre nel recupero del token o del segreto. La regola
dell’osservatore però non chiede un record qualsiasi, ne chiede uno con
almeno una lettura riuscita: se l’unità è sana e il record c’è con
`letture_riuscite` a zero, nessuna istanza col modulo ha risposto, e
quando sono tutte banchi spenti è il caso descritto nel §5.

**Record incompleto (gravità 1).** Il record c’è ma manca una colonna
pretesa. Due cause, e vanno distinte prima di toccare qualcosa: o il
modulo ha smesso di riportare quel campo su qualche istanza, oppure la
regola di raccolta non conosce ancora una colonna che la lavorazione ha
cominciato a emettere. La seconda si riconosce dal fatto che la colonna
è **nuova**, e si ripara aggiornando la regola di raccolta.

**Istanze irraggiungibili (gravità 2).** Una o più istanze di produzione
non hanno risposto: nell’osservatore la regola conta
`irraggiungibili_produzione`, che lascia fuori i banchi (§5), e non il
campo storico `irraggiungibili`. Quali siano lo dice
`irraggiungibili_nomi`, che elenca anche i banchi spenti; quali di quei
nomi siano banchi lo dice l’inventario. Tolti i banchi, guardare quante:
se sono tutte le istanze di produzione, il sospetto è sul perimetro,
tipico l’indirizzo della macchina cambiato, che chiude tutte le liste
insieme. Se è una sola, il sospetto è su quell’istanza.

**Cancello non collaudato (gravità 2).** Un’istanza non è in stato
collaudato. Leggere quale dei due cancelli l’ha declassata: se è il
soffitto di major, l’istanza è stata aggiornata oltre la finestra del
modulo; se è l’impronta, la superficie è cambiata dentro lo stesso
major. Nel primo caso si alza il soffitto prima di ricollaudare, nel
secondo si va direttamente al protocollo di §3. Con `cancelli` vuoto non
c’è nessun declassamento da leggere: il giro non ha letto nessuna
istanza, e suona anche la regola sull’assenza.

**Superficie disomogenea (gravità 2).** Le istanze osservate non
espongono la stessa impronta di superficie. Normale durante un’ondata di
aggiornamenti, in cui le istanze passano alla versione nuova una per
volta; da spiegare se l’ondata è finita.

**Liste di indirizzi divergenti (gravità 2).** Le istanze non ammettono
lo stesso insieme di indirizzi. **Un’impronta unica su tutte significa
che le liste coincidono**; se ne compaiono due, due istanze ammettono
indirizzi diversi, e la differenza va spiegata prima di essere
accettata. L’impronta è un digest di una manciata di indirizzi: lo
spazio dei candidati è minuscolo, e ricostruire il contenuto per
enumerazione costa meno che andare a leggere la configurazione. È un
rilevatore di cambiamento, non un segreto.

**Benvenuto perso (gravità 2).** Un’utenza è nata e il messaggio che la
annuncia alla persona non è partito: `benvenuti_persi` è maggiore di
zero, e fra gli errori del giro c’è `POSTA_BENVENUTO_PERSO`. Non si
ripara da sé: il giro non crea due volte la stessa utenza, quindi non ha
un’altra occasione di mandarlo. E la mail con le chiavi dice al
referente che il nome utente è già arrivato in un messaggio a parte,
quindi la persona riceverebbe la chiave senza nome utente, e dalla
0.28.0 un testo pronto che la rimanda a un benvenuto mai arrivato: il
nome utente e l’indirizzo dell’istanza glieli manda IT, a mano, con i
passi del primo accesso, e dalla 0.22.0 anche la data limite del primo
accesso, la stessa che la chiave ha dato al referente: il giorno in cui
l’account è nato più 59 giorni (§1). Per sapere perché non è partito,
guardare la riga nel registro: un `contact_email` vuoto spiega il caso
da solo; altrimenti il journal della lavorazione riporta la risposta del
servizio di posta, o, dalla 0.31.0, l’allegato che mancava o non si
leggeva («Il benvenuto non e’ partito: …»).

**Accesso perso (gravità proposta 2, da fissare nel foglio dei
parametri).** Una persona ha ricevuto il diritto su un progetto e la
mail che glielo dice non è partita: `accessi_persi` è maggiore di zero,
e fra gli errori del giro c’è `POSTA_ACCESSO_PERSA`. Il diritto c’è, e
il giro non lo manda un’altra volta: la persona non sa di avere
l’accesso, quindi IT le scrive, con l’istanza, l’indirizzo, il numero
del progetto, il ruolo e l’ultimo giorno di accesso, che stanno sulla
riga del registro. Per sapere perché non è partita, guardare la riga: un
`contact_email` vuoto spiega il caso da solo; altrimenti il journal
della lavorazione riporta la risposta del servizio di posta. Non
trattiene niente, e la riga è `applied`. Una persona con recapito
interno che dice di non aver ricevuto la mail: guardare `mail`,
`otherMails` e `officeLocation` dell’account su Entra; senza casella né
esterno la mail è andata al proprietario.

**Credenziale persa (gravità 1).** Un’utenza è nata e la sua chiave non
è arrivata a nessuno: `credenziali_perse` è maggiore di zero. Dalla
0.19.0 conta anche la creazione di cui si è persa la risposta
(`TRASPORTO_CREAZIONE_NON_RAGGIUNGIBILE`, o una risposta che non è di
Graph, o un 5xx di Graph): l’utenza può essere nata con una chiave morta
con il processo, e il giro dopo la troverebbe e la porterebbe ad
`applied` senza che nessuno abbia la chiave. Si conta nello stesso giro,
e conta anche come benvenuto perso; il codice sta negli errori del giro
e sulla riga. Cercare su Entra l’utenza della riga che porta il codice:

- se c’è, la procedura è una sola: reimpostare la chiave su Entra,
  mandarla da sola al referente, e scrivere alla persona nome utente,
  indirizzo dell’istanza e istruzioni. A tutti e due IT dà la data
  limite del primo accesso, che dalla 0.22.0 il benvenuto e la chiave
  portano: qui è il giorno del reset più 59 giorni, perché una chiave
  reimpostata vale almeno 60 giorni dal reset (§1);
- se non c’è, non serve fare niente: la richiesta non era arrivata a
  Graph, il giro dopo crea l’utenza con chiave e benvenuto, e il record
  conta `credenziali_recapitate`. Guardarlo prima di reimpostare.

Il prezzo del conteggio immediato è un allarme per un’utenza mai nata.
Contare al giro dopo sarebbe esatto, ma servirebbe il dettaglio
precedente della riga come memoria, e quella memoria si perde proprio
nei guasti che arrivano insieme a una risposta persa.

**Prima di inseguire un allarme isolato.** L’ingestione ha consistenza
eventuale: per qualche decina di secondi due query identiche possono
vedere «ultimo record» diversi. Una regola che valuta dentro quella
finestra può scegliere un record vecchio e produrre uno scatto che si
richiude alla valutazione dopo. Con una valutazione all’ora e una run al
giorno è raro e costa poco — ma se non lo si sa, è il classico allarme
fantasma che si insegue per settimane.

## 7. Le trappole misurate

Ogni voce è un fatto già pagato una volta. Sono scritte qui perché
ricomprarle costa quanto la prima volta.

**L’ingestione scarta in silenzio le colonne che la regola di raccolta
non conosce.** Chi aggiunge un campo al record e non aggiorna prima la
regola non ottiene un errore: ottiene un record accettato con quel campo
vuoto. Da qui la regola d’ordine: **si aggiorna la regola di raccolta
prima di distribuire la lavorazione** che emette la colonna nuova, mai
dopo.

**[`readr::read_csv()`](https://readr.tidyverse.org/reference/read_delim.html)
ha `trim_ws = TRUE` per default.** Un confronto cella per cella fra due
dizionari diceva «nessuna differenza», ed era lo strumento a dirlo: lo
spazio iniziale che REDCap aggiunge alle celle *Field Annotation* veniva
tagliato in lettura. Ricompare rileggendo con `trim_ws = FALSE`.

**Su Windows `az` è `az.cmd`.** Un URL con una `&` dentro viene
rianalizzato da `cmd.exe`, che spezza il comando. Si passano i parametri
con l’opzione dedicata, senza mettere la `&` nell’URL. E l’uscita in
formato tabulato emette terminatori di riga CRLF: il ritorno a capo va
tolto prima di confrontare la stringa con qualcosa.

**E non è solo la `&`: anche la barra verticale.** Una query di
telemetria è fatta di barre verticali, e passata come parametro a `az`
su Windows viene rianalizzata dalla stessa shell. Il modo in cui si
scopre è il peggiore possibile: **il comando esce zero con una risposta
vuota**, quindi non somiglia a un errore ma a un workspace senza dati —
che è la conclusione sbagliata più costosa che si possa trarre guardando
la telemetria.

L’aggiramento che vale per entrambe è lo stesso, e toglie la causa
invece di schivarla: si chiede il token con `az` e si esegue la chiamata
come richiesta REST, con la query nel corpo. Un corpo JSON non passa da
nessuna shell, quindi nessun carattere ha bisogno di essere protetto.

**Alcune sottoutilità di `az` chiedono conferma interattiva per
installare un’estensione.** In una shell non interattiva muoiono con un
errore di lettura da terminale, che non ha niente a che vedere con il
comando. Si aggira chiamando l’API di gestione direttamente, che non
installa niente.

**`accountEnabled` non torna se non lo si seleziona.** La lettura di
un’utenza dalla riga di comando omette la proprietà se non la si chiede
esplicitamente, e in formato tabulato esce come «nessun valore» — che si
legge come «disattivato» o come «non so», a seconda di come si è
disposti. Va chiesta con la selezione esplicita dei campi.

**Bloccare l’utenza nel sistema di identità non ferma il canale**, e va
tenuta bloccata: il token dell’API non passa dal sistema di identità,
quindi l’unica credenziale che apre il registro resta quella in Key
Vault. **Non** sospendere invece l’utente *dentro* REDCap: è una leva
dal nome simile e blocca anche l’API.

**Tre servizi Azure con consistenza eventuale.** Una rilettura immediata
non è una verifica. Vale per l’ingestione della telemetria, per lo stato
delle regole d’allarme e per le proprietà di un’utenza appena
modificata. Quando la domanda è «è cambiato davvero?», la risposta si
prende due volte a distanza.

**`paste0("X:", character(0))` torna `"X:"`, non `character(0)`.** Un
vettore vuoto in [`paste0()`](https://rdrr.io/r/base/paste.html) non
propaga il vuoto: lo riempie. È il modo in cui un elenco di errori vuoto
diventa un elenco di un errore senza contenuto, che poi viene contato
come «c’è un problema».

**Il modulo si distribuisce con `git archive`, mai copiando dal working
tree.** Su Windows la copia dal working tree porta con sé i terminatori
di riga CRLF, e il PHP arriva sull’istanza diverso da quello in git. E
in PowerShell la pipe fra `git archive` e `ssh` **corrompe l’archivio**:
la pipe non è binaria. Si scrive il tar su file e lo si trasferisce, in
due passi.

**[`httr2::req_timeout()`](https://httr2.r-lib.org/reference/req_timeout.html)
rimette il tempo di connessione al valore di libcurl.** Imposta
`connecttimeout = 0`, cioè 300 secondi: il tempo di connessione va messo
dopo, con `req_options()`, o sparisce. E un nome d’opzione che libcurl
non conosce non è un avviso: è un errore prima della chiamata, che
[`module_call()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_call.md)
leggerebbe come istanza irraggiungibile su ogni chiamata. Lo prova un
test che manda la richiesta vera al loopback. Per questo i due limiti si
mettono con
[`req_limits()`](https://ubesp-dctv.github.io/ubep.azure/reference/req_limits.md),
che li scrive nell’ordine giusto, in ogni porta del pacchetto.

**Il verde di un controllo mai stato rosso vale poco.** Ogni guardia di
questo canale è stata provata in entrambe le direzioni, e in un caso
pinnando la finestra su record storici di stato noto invece di iniettare
record falsi nella tabella — che poi resterebbero a inquinare ogni
lettura futura.

## 8. Dove stanno i valori

Nel **foglio dei parametri di esercizio**, nella cartella condivisa. Il
rimando è sempre **per nome del parametro**, mai per posizione nel
foglio, così che riordinare il foglio non invalidi questa guida.

Il foglio raccoglie otto famiglie:

- il registro delle richieste: URL, istanza, identificativo del
  progetto, nome del modulo e numero dei campi;
- l’utenza di servizio: nome utente, gruppo di appartenenza, stato
  dell’account, ruolo sul registro;
- i segreti **per nome**: il Key Vault, il token del registro, il
  segreto del modulo per ciascuna istanza, e dalla 0.26.0 la chiave di
  sola lettura delle soppressioni del servizio di posta, il cui nome la
  lavorazione del rapporto legge da `registro.segreto_soppressioni`
  nell’inventario delle istanze;
- la macchina del perimetro: nome, dimensione, indirizzo pubblico, alias
  di connessione, unità di sistema e orario;
- la telemetria: workspace, tabella, punto di raccolta, regola di
  raccolta, gruppo di azione;
- le variabili dell’unità di sistema, che è dove entrambe le lavorazioni
  prendono i nomi delle risorse e gli interruttori — la scrittura, la
  posta, il dirottamento delle notifiche;
- gli allarmi: le regole attive per ciascuna delle due lavorazioni, la
  loro gravità, la finestra e lo stato di collaudo;
- la flotta osservata: quali istanze hanno il modulo, le due impronte
  correnti, il numero di coppie e quante hanno una scadenza.

I tempi massimi delle chiamate non stanno nel foglio ma nel pacchetto:
[`module_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_timeouts.md)
per il modulo (300 secondi in tutto, 10 per connettersi, dalla 0.27.0),
[`register_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_timeouts.md),
[`directory_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_timeouts.md)
e
[`mail_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_timeouts.md)
per registro, Graph e posta (60 e 10, dalla 0.27.0), 30 secondi per le
soppressioni. Le unità `systemd` hanno un loro tempo massimo dalla
0.26.0, nel foglio.

**Dalla 0.21.0 una variabile dell’unità è sempre obbligatoria e un’altra
lo è con la posta accesa**, e senza la prima la lavorazione non parte:

- **`UBEP_CANALE_UTENTE`** è lo username REDCap che possiede il token
  del registro, cioè l’utenza che scrive per conto del canale, o più
  d’uno separati da virgole quando il token è cambiato di mano: la
  vecchia utenza resta nell’elenco, perché tolta i suoi passaggi e i
  suoi sigilli non valgono più, ma perde il token e il diritto di import
  sul registro (§4, «Se l’account del token del canale cambia»). Nessuna
  persona usa un’utenza dell’elenco: le sue scritture si credono come
  del canale, e chi la usasse non comparirebbe come autore di niente.
  Spazi ai bordi di ogni voce tolti, voci vuote scartate. Serve alle due
  lavorazioni, il giro e il rapporto: sono gli unici account a cui si
  crede quando dicono di chi è una riga e che cosa è stato eseguito
  (§4). Se manca, o è fatta di soli spazi e virgole, la lavorazione si
  ferma con un errore che la nomina, prima di leggere qualunque cosa;
  l’unità muore, non lascia record, e suona l’allarme sull’assenza. La
  legge la macchina e non si scrive nel repository, che è pubblico: il
  nome sta nel foglio dei parametri.
- **`UBEP_POSTA_COPIA`** è l’indirizzo di IT in copia. Nel giro è
  obbligatoria con la posta accesa (`UBEP_POSTA=1`): è anche l’unico
  destinatario dell’esito di una riga senza proprietario stabilito, e
  senza di lei quell’esito non partirebbe. Se manca, il giro si ferma
  con un errore. Nel rapporto era già il destinatario del rapporto a IT
  (§9).

**Ogni riga del foglio porta la data in cui il valore è stato
verificato**, e non quella in cui è stato scritto. Su servizi con
consistenza eventuale «quando l’hai guardato» è parte del valore: una
riga senza data è una riga di cui nessuno sa se è ancora vera.

Le righe della flotta osservata **non si modificano a mano**: sono
misure, e il loro valore corretto è quello che la lavorazione riporta.
Stanno nel foglio perché chi legge un allarme deve poter confrontare ciò
che vede con ciò che era normale l’ultima volta che qualcuno ha
guardato.

## 9. Il rapporto mensile ai referenti

**Una mail al mese per referente, con solo il nuovo e l’inatteso.** Non
l’elenco di tutte le utenze: gli accessi attivati nel mese, per
informazione, e le persone che a 30 giorni dall’attivazione non sono
ancora entrate sul server. Dalla 0.23.0 (la fase 2) ci sono altre due
voci: le persone senza accessi da più di un anno, e le scadenze del
mese. Le prime due si leggono dal server stesso, con l’operazione
`accounts` del modulo; finché un server non si legge, la voce lo dice, e
non scrive «nessuno». Un «tutto in ordine» che coprisse una voce non
misurata direbbe il falso.

**Il rapporto legge e manda posta, e basta.** Non scrive nel registro,
non tocca Entra. Alle istanze chiede **solo `accounts`**, che legge
soltanto, e solo i nomi delle righe di quel server. Al servizio di
posta, dalla 0.26.0, solo `GET` sulle liste di soppressione
([`suppression_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/suppression_read.md),
una porta che la guardia controlla come le altre). È questo che gli
permette di stare fuori dal cammino del canale, e una guardia in
`tests/testthat/test-runner-guardie.R` lo tiene tale: segue per nome
ogni funzione che
[`provisioning_report()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_report.md)
raggiunge, anche attraverso gli aiuti, e nega qualunque scrittura;
ammette la sola porta
[`module_accounts()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_accounts.md),
e
[`module_call()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_call.md),
[`module_state()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_state.md),
[`module_apply()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_apply.md)
e
[`module_revoke()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_revoke.md)
restano irraggiungibili. Una seconda guardia legge la lavorazione.

### A chi va, e che cosa dice

Una riga del registro è **del suo proprietario**, letto dal log come lo
legge il giro
([`log_owner()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_owner.md),
§4), e non di `requested_by` né del valore di `owned_by`, che un import
scrive com’è. Fino alla 0.20.1 era il creatore; ora una riga può essere
passata a un altro referente. È la stessa persona che il giro chiama ad
approvare una modifica altrui. **Il rapporto del mese M attribuisce ogni
riga al proprietario in carica alla fine di M**: l’ultima scrittura di
`owned_by` del canale con data entro quel mese, oppure il creatore. Il
rapporto si ritenta per più giorni, con l’elenco dei dovuti e il
registro degli invii per destinatario, e con il proprietario «di oggi»
l’elenco potrebbe cambiare fra un tentativo e l’altro: una riga passata
il 3 si sposterebbe dal rapporto di un referente a quello di un altro
dopo che uno dei due è già partito. Una persona chiesta da due referenti
compare nel rapporto di ciascuno, con le sole righe sue. Contano le
righe con `request_status = active` che il canale ha eseguito,
`outcome = applied` oppure `applied_seal` non vuoto, qualunque sia
l’esito
([`report_scope()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_scope.md),
dalla 0.25.0): una riga eseguita e poi ferma ha ancora sull’istanza
l’accesso eseguito, perché il giro toglie solo ciò che una riga chiede
di togliere. Restano fuori le righe ferme su
`TRASPORTO_ACCOUNT_DISATTIVATO`, che hanno una sezione nella mail a IT,
e le righe mai eseguite. Per decidere che una riga è stata eseguita
basta il campo: il rapporto non concede niente. Riceve il rapporto chi
ne ha almeno una attivata entro la fine del mese coperto, e un «tutto in
ordine» è un rapporto anche lui. Una riga scaduta che nessuno ha
revocato resta nel conteggio finché c’è, senza giudizio sul primo
accesso né sull’anno senza accessi: per escluderla dal mese dopo la
scadenza il punto è la riga `keep` di
[`report_rows()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_rows.md).

**Il nome eseguito.** Ai server si chiede l’account che ha l’accesso,
non quello che il registro porta adesso
([`report_executed_register()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_executed_register.md)).
Col sigillo fermo è il registro; col sigillo mosso (una riga `held`, una
riga su cui la porta delle identità della 0.24.0 o della 0.25.0 ha
scritto il nome nuovo dopo un account cambiato su Entra) è la versione
eseguita che
[`log_executed_row()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_executed_row.md)
ricostruisce dal log e il sigillo del canale verifica (§4, «Una riga
eseguita non cambia coppia»), istanza e progetto compresi. Il sigillo
creduto è quello del log, come nel giro, quando l’utenza del canale è
configurata. Dalla 0.26.0 la lettura non ha bisogno degli approvatori di
IT: la lavorazione li passa ancora, e il rapporto non li legge. Se la
versione non è verificata, o il log non dice il nome, la riga conta
senza giudizio e senza domande ai server, e la mail a IT dice che il
registro degli eventi non dice con quale nome è stata eseguita. Accanto
a ogni riga ferma le voci scrivono l’esito. Una revoca eseguita dal giro
e poi toccata da qualcuno ha il sigillo mosso ma l’accesso tolto: la
versione verificata lo dice (`request_status` eseguito `revoked`) e la
riga non è ferma; una revoca scritta mentre un giro girava non è
eseguita, e resta fra le ferme, come una versione non verificata.

Nella voce A una richiesta nuova dice se l’account era nuovo: lo è
quando Entra l’ha creato non prima del minuto in cui è nata la riga,
entrambe le ore in ora italiana, e la nascita della riga si legge dallo
stesso evento da cui si prende il creatore. Non da `identity`, che il
giro porta da `created` a `existing` già al giro dopo la creazione
(misurato in produzione il 2026-10-16): letta lì, ogni account fatto dal
canale risulterebbe già esistente. Un account fatto a mano da IT dopo la
richiesta risulta nuovo, che è ciò che vede il referente; se manca una
delle due date la frase non c’è.

Le due forme si distinguono dalla **prima parola dell’oggetto**, che è
ciò che si vede nell’elenco della posta, dopo il prefisso «\[REDCap\] »
che apre l’oggetto di tutte le mail del canale dalla 0.32.0:
`[REDCap] Tutto in ordine: accessi REDCap, <mese> // All clear: REDCap access, <month>`
oppure
`[REDCap] Da guardare (N): accessi REDCap, <mese> // To review (N): REDCap access, <month>`,
con N le persone distinte elencate per esteso nelle prime due voci,
ciascuna con la sua traduzione inglese dopo la barra. Dalla 0.32.0 i due
testi sono separati da `=== ENGLISH START ===` e `=== ENGLISH END ===`
(prima da una riga `---`), e l’oggetto ha l’inglese dopo « // ». Il
numero sta fra parentesi nell’oggetto perché la prima parola basti, e
senza un secondo «due punti» di fila. La prima riga del corpo ripete la
forma: `TUTTO IN ORDINE` oppure `DA GUARDARE: N` (in inglese
`ALL CLEAR`, `TO REVIEW: N`), con il numero dopo i due punti, perché
subito prima di un elenco numerato si leggerebbe come il punto 2. Le
voci vengono in quest’ordine: 1. senza primo accesso al server, 2. senza
accessi da più di un anno, 3. scadenze, poi gli accessi attivati. Nella
forma «tutto in ordine» la 1 dice «nessuna»; la 2 dice «nessuno» oppure,
con nessuno elencato, porta solo la riga delle già segnalate o quella
dei server non controllati; la 3 compare se c’è qualcosa, gli attivati
sempre, con «nessuno» se non ce ne sono. Né le scadenze né gli attivati
contano in N: sono per informazione. Italiano sopra, inglese sotto, IT
in copia all’indirizzo di `UBEP_POSTA_COPIA`.

Ciò che non ha un referente a cui andare va **a IT, e a nessun altro**,
in una mail sola e solo quando c’è qualcosa, allo stesso indirizzo:

- le righe il cui proprietario il log non stabilisce (nessuna creazione
  lo nomina, o una `owned_by` senza autore sta sopra quella del canale),
  o ha l’account disabilitato, assente o non leggibile su Entra; il
  proprietario disabilitato non riceve niente;
- le persone il cui account non si sa giudicare: disabilitato, assente,
  senza data di creazione;
- le righe applicate di cui il log non dice da quando: perché non porta
  la scrittura del sigillo da parte del canale, oppure, senza l’utenza
  configurata, perché i campi del canale li scrivono due account e non
  si sa quale abbia eseguito la riga. La mail distingue i due casi, che
  mandano a cercare cose diverse. Con l’utenza configurata un sigillo
  scritto da un altro account non data niente;
- **i server non letti** (dalla 0.23.0): ogni server a cui il rapporto
  ha chiesto `accounts` e che non ha risposto, anche se gli si chiedeva
  solo una riga ferma. Con il motivo a parole (modulo non aggiornato,
  non raggiungibile, segreto non leggibile o rifiutato, errore con il
  suo codice), quante coppie persona-server sono ricadute su Entra e
  quante sono rimaste «non controllate» per l’anno senza accessi;
- **le richieste ferme su un account disattivato** (dalla 0.23.0): le
  righe attive con `TRASPORTO_ACCOUNT_DISATTIVATO` nel dettaglio
  dell’esito, anche fra più codici, che il rapporto non vedeva perché
  non sono `applied`. Dalla 0.22.0 ogni riga attiva su un account
  disattivato finisce qui, quindi la sezione è anche quella dei
  disattivati per un primo accesso che non è arrivato. Per ogni riga, se
  il server è letto, la mail dice se la persona è mai entrata lì. È una
  sezione sola e non il conteggio a parte dei «disattivati per mancato
  primo accesso»: distinguerli chiede di leggere
  `forceChangePasswordNextSignIn`, e il permesso meno privilegiato per
  farlo è di scrittura; le due date di Entra non bastano, perché la
  regola dei 60 giorni sostituisce la chiave prima di disattivare. Il
  perché di una disattivazione lo sa IT, che la fa;
- **le richieste ferme con un accesso eseguito** (dalla 0.25.0): le
  righe sigillate e non `applied`, attive, o revocate e non eseguite
  (ferme sul cancello, in attesa del proprietario, o su un cambio di
  coppia o di account: `DATO_AMBITO_NON_AUTORIZZATO`, `held`,
  `DATO_COPPIA_CAMBIATA`, `TRASPORTO_NOME_RIASSEGNATO`,
  `TRASPORTO_ACCOUNT_RINOMINATO`, `TRASPORTO_IDENTITA_CAMBIATA`). Per
  ciascuna l’esito con i codici (senza il sigillo che `SIGILLO_DIVERSO`
  porta per il proprietario), se è revocata, se la persona è mai entrata
  sul server col nome eseguito, oppure perché quel nome non si sa, e il
  proprietario. Una riga su `TRASPORTO_NOME_RIASSEGNATO` compare senza
  il nome eseguito (dalla 0.27.0), perché è di un altro account e i suoi
  accessi non sono della persona. Non una revoca che il log dice
  eseguita e poi toccata, né una riga con
  `TRASPORTO_ACCOUNT_DISATTIVATO` fra i codici, che ha la sua sezione.
  Una riga può stare anche fra quelle senza referente, e conta una volta
  in N;
- **i recapiti e i referenti in soppressione presso il servizio di
  posta** (dalla 0.26.0, «Ogni giorno, non una volta al mese» sotto): le
  richieste attive con un recapito della persona in una lista che
  sopprime, una riga per richiesta con istanza, progetto, nome,
  indirizzo, lista e data della voce, e gli indirizzi dei referenti in
  una lista che sopprime, ciascuno una volta. Una riga per dire che cosa
  significa e che cosa fare: capire la causa, correggere il recapito con
  il referente o revocare la richiesta, poi togliere l’indirizzo dalla
  lista nella console del servizio. La casella di IT non è elencata: la
  mail non le arriverebbe, e la dice la sua regola. Le due sezioni si
  scrivono con la lettura del giorno; rendono dovuta la mail a IT da
  sole solo alla prima lettura intera del mese, il giorno d’invio, e
  dopo si aggiungono a una mail a IT dovuta per altro, mai a metà mese
  da sole.

L’oggetto e la prima riga della mail a IT hanno la stessa forma di
quella dei referenti
(`[REDCap] Da guardare (N): rapporto REDCap per IT, <mese> // To review (N): REDCap report for IT, <month>`),
con N le righe elencate: un server è una riga, una richiesta ferma è una
riga, e una riga che sta in due sezioni conta una volta. La mail a IT
parte anche con la sola sezione dei server non letti o delle richieste
ferme.

La colonna `senza_creatore` di `UbepRapporto_CL` **non si è
rinominata**, e dalla 0.21.0 vuol dire «senza proprietario stabilito»:
rinominarla sarebbe un cambio di schema senza beneficio.

Il referente a cui appartengono persone mandate a IT senza giudizio lo
legge nella sua mail, in una riga di conteggio («Persone non
giudicabili, segnalate a IT: N»). Non cambia il verdetto né il numero
nell’oggetto, che dicono ciò che si è misurato; ma un «tutto in ordine»
che tacesse quelle persone coprirebbe una voce non misurata.

### La data di attivazione

È il **primo evento del log della riga che scrive `applied_seal`**,
firmato dall’utenza del canale, e non `outcome_at`: l’esito si riscrive
a ogni esito, e una riga passata da `applied` a `transport_error` e
tornata `applied` sembrerebbe attivata due volte. Una riga rieseguita
dopo una modifica scrive un sigillo nuovo, e la voce A la elenca come
modificata.

La persona è datata dalla prima esecuzione della serie più recente di
esecuzioni fatte per quel nome utente
([`report_person_since()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_person_since.md),
dalla 0.25.0), non dalla prima dopo l’ultima scrittura di `username`: un
nome che la porta delle identità o un referente ha scritto e poi
riscritto com’era, senza un sigillo nuovo, non lascia più la persona
senza data e fuori dal primo accesso.

Tre cose da sapere quando si legge il codice:

- il log si chiede con `record`, e **gli eventi si filtrano per riga
  anche nel pacchetto**: misurato il 2026-10-16 che `exportLogging`
  rispetta il parametro, il filtro resta perché non costa niente, e
  un’istanza che lo ignorasse risponderebbe col log intero;
- il log porta l’ora locale dell’istanza, misurato di nuovo il
  2026-10-16 (primo sigillo alle 22:04 del log, `outcome_at` alle 20:03
  UTC), e il mese si taglia in ora italiana: si confronta la stringa,
  senza conversioni che possano spostare di mese una riga attivata
  l’ultima sera;
- **il registro riusa i `record_id`**: un id cancellato e ricreato porta
  nel log anche la storia della riga di prima. Il rapporto legge il log
  da
  [`log_of_record()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_of_record.md),
  che ne tiene la sola vita attuale, dall’ultima creazione in poi, come
  per il giro (§4); il creatore è quello della riga di oggi, perché
  [`log_creators()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_creators.md)
  prende la creazione più recente.

### Il primo accesso, dal server

**Una riga per persona e server**, non per persona: chi ha accesso a due
server può essere entrato in uno e non nell’altro. La coppia entra se la
riga è `active`, `applied`, non scaduta, attivata da almeno 30 giorni, e
il server dice che la persona non è mai entrata: nessuna riga in
`redcap_user_information` per quel nome, oppure `user_firstvisit` nullo.
Per il server il rapporto chiama
[`module_accounts()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_accounts.md),
che chiede `accounts` al modulo (contratto 4) solo per i nomi delle
righe di quel server, a pezzi di 500 al più, e a ogni nome chiesto il
modulo risponde con una voce, anche se la persona non c’è: «manca dalla
risposta» non deve mai voler dire «mai entrata».

**Su un server letto decide il server, e Entra non conta più per questa
voce.** Il segnale del server dice proprio «su quel server», e non
sbaglia con una chiave reimpostata da IT, che sposta la data su Entra e
fa sparire la persona dalla voce.

**Su un server non letto la coppia ricade sulla regola di Entra della
fase 1**, e la riga lo dice («letto da Entra: il server non ha
risposto»). Un server non è letto quando è spento, quando il modulo è
ancora al contratto 3 (risponde 501 e il client lo legge come
`TRASPORTO_CONTRATTO_DISALLINEATO`, «modulo non aggiornato»), quando il
segreto non si legge, o per qualunque errore. Altrettanto vale una
risposta che tace un nome chiesto, o senza `accounts` utilizzabile, o
con una data che non si legge: il server si tratta come non letto
(`INTERNO`) e le coppie ricadono, perché letta così com’è la persona
mancante risulterebbe «mai entrata», un falso positivo mandato al
referente. Il confronto dei nomi è senza maiuscole e spazi ai bordi, nel
modulo e nel client, per la stessa ragione.

Un account abilitato la cui `lastPasswordChangeDateTime` coincide con la
`createdDateTime` **entro 60 secondi** non è mai stato usato: il canale
crea gli account con il cambio della chiave obbligatorio al primo
accesso, e la chiave nasce nella stessa chiamata che crea l’account. La
tolleranza sta in
[`report_tolerance()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_tolerance.md),
in un posto solo, e una misura nuova la cambia in una riga. Confermata
il 2026-10-16 sugli account abilitati del tenant: quelli che risultano
mai usati stanno a 0 secondi, nessuno fra 1 e 30, pochi fra 31 e 120; un
account fatto a mano dal portale e usato una volta sta a 172. Il
permesso è `User.Read.All`, quello che il giro ha già, e il campo in più
sta in
[`directory_fields()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_fields.md),
quindi anche la spazzata del giro lo chiede. Dalla 0.23.0 questa regola
serve in due posti: il ripiego sui server non letti, e la **data
limite**.

**La data limite compare solo quando la chiave è ancora quella della
creazione**, cioè quando le due date di Entra coincidono entro i 60
secondi. La chiave consegnata vale almeno 60 giorni dalla creazione o
dall’ultimo reset, e un account che nessuno usa viene disattivato, mai
cancellato; la riga dice «deve entrare entro il ; dopo, la chiave
consegnata può non valere più e, più avanti, l’account viene
disattivato», con la data di
[`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md)
sul `createdDateTime` dell’account. A quella data la regola sugli
account mai usati sostituisce la chiave, e la disattivazione viene dopo:
fino alla 0.30.1 la riga diceva «poi l’account viene disattivato», che
non era esatto. **Quando le date divergono la riga dice solo che su quel
server la persona non è mai entrata**, senza data e senza dire se usa
l’account UBEP: divergono per chi è entrato, per una chiave reimpostata
da IT e per una chiave sostituita alla scadenza dei 60 giorni, e Entra
non distingue i tre casi. Per la stessa ragione una data limite dopo un
reset non si può calcolare dal rapporto. **Una data limite già passata
non si scrive come scadenza**: la riga dice che la data per il primo
accesso è passata, che la chiave consegnata può non valere più, e che
per averne una nuova si risponde alla mail delle chiavi (fino alla
0.32.0 la riga diceva «la mail della chiave»).

Che cosa non si vede più, e che cosa resta:

- la **chiave reimpostata da IT** non nasconde più la persona, su un
  server letto: il segnale è del server. Sui server non letti resta
  com’era;
- un **account che esisteva da prima** non confonde più la voce su un
  server letto: il server dice se la persona è entrata *lì*. Sui server
  non letti il segnale dice ancora «è entrata con l’account UBEP», non
  «è entrata su REDCap»;
- una persona **chiesta su due server** ha due righe, e può comparire
  per uno solo.

**I 30 giorni partono dalla persona, non dalla riga.** Contano dal più
tardo fra il primo sigillo del canale dopo l’ultima scrittura di
`username` nella vita attuale della riga
([`report_person_since()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_person_since.md))
e la nascita dell’account su Entra, in ora italiana. Uno `username`
corretto con una modifica, o un account ricreato, altrimenti
erediterebbero i mesi di un’altra persona. La voce A resta datata dalla
riga: la richiesta è quella attivata allora. Su una coppia le date e i
«da N mesi» sono quelli della richiesta più vecchia **su quel server**.

La voce dice da quanti mesi di trenta giorni la persona risulta senza
primo accesso, e in quali rapporti precedenti dello stesso referente è
già comparsa, per quella coppia: si rilegge dal registro degli invii dei
mesi prima. Se il file di uno di quei mesi non si legge, per le persone
che poteva contenere la mail non dice né «prima segnalazione» né
«segnalata anche», e il record porta `RAPPORTO_STORICO_ILLEGGIBILE`:
quei file servono a quella frase e a niente altro, quindi non fermano
l’invio.

### L’ultimo accesso, dal server

La voce 2 dice chi ha accesso da più di un anno e su quel server non
entra da più di un anno. **Una riga per persona e server**, e la coppia
entra se: riga `active`, `applied`, non scaduta, attivata da **più di
365 giorni**, server letto, la persona c’è con un `user_firstvisit`, e
il più recente fra `user_lastlogin` e `user_lastactivity` risale a più
di 365 giorni prima della lettura, in ora italiana (le date arrivano dal
modulo in UTC). Se mancano tutte e due ma c’è `user_firstvisit`,
l’ultimo accesso è quello. Chi non è mai entrato non è qui: è la voce 1.

**Per esteso il mese in cui la coppia supera la soglia**; i mesi dopo,
una riga di conteggio («già segnalate nei mesi scorsi e ancora senza
accessi»), perché nominare ogni mese le stesse persone farebbe del
rapporto un elenco. Il registro degli invii ricorda anche queste coppie.
**Un server non letto non dà mai «nessuno»**: la voce dice «non
controllato» per le sue coppie candidate e il server va a IT. L’anno si
conta dalla prima esecuzione della riga da parte del canale, o dalla
nascita dell’account se è più recente: con il canale che scrive dal 15
agosto 2026, nessuna coppia può entrare prima della seconda metà di
agosto 2027. La voce ha, come la prima, un sottotitolo e un «che cosa
fare».

### Le scadenze del mese

Una voce **per informazione**, che non conta nell’oggetto: le righe
`active`, `applied`, con `expiration` dopo il giorno della lettura
(escluso) e fino all’ultimo giorno del mese in cui si manda (compreso),
in ora italiana. Il rapporto del 1° dicembre dice «Scadono entro
dicembre». Una riga per scadenza: persona, server, progetto, data. Si
legge dal registro, senza il modulo, e per questo ci sono anche con un
server non letto.

### Ogni giorno, non una volta al mese

Una regola d’allarme sui log guarda indietro al più due giorni, quindi
una lavorazione mensile non si sorveglia con «nessun record nell’ultimo
mese». Il rapporto gira **ogni giorno**: legge, calcola e lascia un
record; dal primo del mese manda il rapporto del mese prima a chi non
l’ha ancora ricevuto, finché il mese non è completo. Un registro
illeggibile il 28 si vede il 28.

**Il registro degli invii** sta nella cartella di stato dell’unità, un
file per mese coperto (`AAAA-MM.json`): per ogni rapporto, quando è
partito e quali coppie persona-server nominava, nelle due voci (senza
primo accesso, senza accessi da un anno; le «già segnalate» della
seconda sì, le «non controllate» no, perché non sono state dette). Non è
una copia dello stato che il canale rilegge: nel file non c’è niente del
registro né di Entra, solo la traccia di un evento che altrimenti non ne
lascia. **I file della 0.22.0, con le sole persone, valgono per tutti i
server della persona**: il prezzo è un «segnalata anche» vero della
persona e forse non di quel server, mai una perdita. Una lista di
persone di una forma che il lettore non conosce rende illeggibile il
file del mese (non lo legge come vuoto): letto male, manderebbe doppioni
o perderebbe «segnalata anche». Si scrive **dopo** l’invio riuscito,
come il giro scrive nel registro dopo aver mandato: il prezzo accettato
è un doppione, mai una perdita. Un file del mese coperto che non si
legge non vale per vuoto: il rapporto non manda niente e lo dice con
`RAPPORTO_INVII_ILLEGGIBILI`. Lo stesso codice può venire dal file
illeggibile di un mese più vecchio, letto per recuperarlo
([`report_lost_months()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_lost_months.md)):
quel mese si esclude e il resto prosegue.

**Un giorno in cui qualcosa non si è letto non manda niente**: registro,
creazioni, anagrafica, il log di una riga attiva, il registro degli
invii del mese coperto. Un rapporto composto su mezza lettura sarebbe
sbagliato per qualcuno, e il giorno dopo si riprova. **Fa eccezione la
lettura dei server**: un server non letto non è un errore del rapporto,
non entra in `errori`, non tocca `letture_complete` e non ferma l’invio.
Si conta in `istanze_non_lette`, va nella mail a IT, e le sue coppie
ricadono su Entra (voce 1) o restano «non controllate» (voce 2).
Altrimenti un banco spento con righe sopra, o il primo passo della posa,
farebbe fallire ogni esecuzione giornaliera. Lo stesso, dalla 0.26.0,
per la lettura delle soppressioni (sotto): mancata, mette il suo codice
in `errori` e lascia nulle le sue colonne, ma non ferma l’invio. Un
giorno in cui il resto non si è letto non sa nemmeno chi è dovuto,
quindi **giudica il mese sui dovuti dell’ultima lettura completa**, che
ogni lettura completa tiene accanto al registro degli invii
(`AAAA-MM.dovuti.json`, i soli nomi che il registro degli invii già
porta). Così una lettura mancata il 15 non fa sembrare in ritardo un
mese consegnato il primo; senza nessuna lettura completa del mese, il
mese non si dice in ritardo, e a parlare è l’allarme sull’assenza.

**I mesi persi si recuperano, dalla 0.23.0.** Il primo del mese il
rapporto passa al mese appena finito; un mese rimasto indietro, fino
alla 0.22.0, non partiva più e lo diceva solo
`RAPPORTO_MESE_PRECEDENTE_INCOMPLETO`. Ora il primo giro che riesce a
mandare manda prima i rapporti dei mesi persi, dal più vecchio, poi
quello del mese corrente. Il recupero è limitato:

- **solo le esecuzioni vere recuperano**. Un mese forzato o dirottato
  scriverebbe, nel registro degli invii vero di un mese perso, un
  rapporto partito verso l’indirizzo di collaudo, e il referente non lo
  riceverebbe mai;
- **non prima di ottobre 2026**, il primo mese coperto dal rapporto,
  **né prima del mese più vecchio con un file nella cartella di stato**
  (il registro o i dovuti, non quelli di collaudo): una cartella persa o
  ricreata farebbe partire a ogni referente una raffica di rapporti in
  ritardo, uno per mese da ottobre;
- **un mese è perso** se manca un dovuto (escluso IT) nel suo registro,
  o non ha i dovuti salvati; i destinatari sono quelli salvati per quel
  mese, altrimenti quelli calcolati oggi per quel mese, e il rapporto
  parte solo a chi non è già nel registro del mese; si scrive lì con la
  data vera, come se fosse partito in tempo. Il rapporto a IT non si
  recupera.

**Il rapporto recuperato porta i soli accessi attivati in quel mese**,
letti dal log come sempre, e fra questi solo quelli ancora attivi oggi:
un accesso attivato nel mese perso e revocato dopo non compare, e la
riga «Accessi attivati nel mese: nessuno» può dire nessuno anche quando
ce n’era uno. Le altre voci dipendono dallo stato di oggi e sarebbero
uguali in ogni mail: stanno solo nel rapporto del mese corrente, a cui
il recuperato rimanda. Oggetto
`[REDCap] In ritardo, <mese>: accessi REDCap // Late, <month>: REDCap access`,
prima riga `IN RITARDO, <MESE>`. Un recupero che non riesce non ferma il
rapporto del mese corrente. Un mese che dopo il giro è ancora perso
(invio fallito, registro non scrivibile) lo dice
`RAPPORTO_MESE_PRECEDENTE_INCOMPLETO`, e il registro o i dovuti
illeggibili di un mese vecchio lo escludono con
`RAPPORTO_INVII_ILLEGGIBILI` o `RAPPORTO_DOVUTI_ILLEGGIBILI`.

**Le soppressioni del servizio di posta**, dalla 0.26.0. SendGrid tiene
cinque liste per account. Su *Bounces*, *Spam Reports*, *Invalid Emails*
e *Global Unsubscribes* un indirizzo è soppresso: ogni invio successivo
risponde 202 e non parte, e il canale lo conta come recapitato. Su
*Blocks* no: il blocco riguarda un invio, e il successivo può passare.
La lavorazione del rapporto legge ogni mattina le cinque liste per
intero, con una chiave che sa solo leggerle
([`suppression_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/suppression_read.md):
solo `GET`, a pagine fino alla prima vuota, trenta secondi per
richiesta), prima di tutto il resto e senza che una lettura mancata
fermi qualcosa: `TRASPORTO_SOPPRESSIONI_NON_LEGGIBILI` se non si legge
la prima pagina di una lista, `TRASPORTO_SOPPRESSIONI_INCOMPLETE` se
manca una pagina dopo o la lista non finisce. Poi le incrocia, senza
badare a maiuscole e spazi, con tre classi di destinatari
([`suppression_recipients()`](https://ubesp-dctv.github.io/ubep.azure/reference/suppression_recipients.md),
[`suppression_match()`](https://ubesp-dctv.github.io/ubep.azure/reference/suppression_match.md)):
la casella di IT (`UBEP_POSTA_COPIA`), i referenti delle righe attive
(il proprietario che il log nomina, `owned_by`, il creatore) e i
recapiti delle persone, calcolati con la funzione del giro
([`mail_access_recipients()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_access_recipients.md))
più *Contact e-mail* quando il canale ha creato l’account. Le quattro
liste che sopprimono sono uno stato; *Blocks* e le voci nuove dei
recapiti sono un evento: le voci create nelle 24 ore prima dell’ultimo
taglio delle 06:30 UTC, l’ora del timer, così che ogni voce conti un
giorno solo; se il timer cambia ora, il taglio va cambiato con lui. Il
record porta solo conteggi; gli indirizzi, con lista, classe, righe,
data della voce e motivo, vanno nel journal dell’unità, dopo la riga
`soppressioni:`. Un indirizzo lo toglie dalla lista IT, a mano, nella
console di SendGrid, dopo averne corretto la causa: la chiave del
rapporto non può farlo.

Senza il nome del segreto nell’inventario, o con un segreto illeggibile,
la lavorazione non legge le liste, non mette nessun codice in `errori`
ed esce come prima: lo dice solo `soppressioni_lette` falso. Con la
chiave e una lettura fallita il codice entra in `errori`, e la
lavorazione esce con 1 come per ogni altro codice.

### Gli avvisi della regola sugli account mai usati

Dalla 0.30.0 la lavorazione del rapporto manda ai referenti due avvisi
su ciascuna persona per cui hanno chiesto l’accesso, oltre al rapporto
del mese. Sono notizie del giorno, e vanno al proprietario che il log
nomina oggi, non a quello di fine mese; una mail per referente e per
tipo di avviso, con l’elenco delle persone, senza IT in copia (le
risposte arrivano a IT per il `reply_to` della posta, come quelle alla
mail delle chiavi). Come il rapporto del mese, non scrivono a un
referente che la directory non dice attivo (disabilitato o non trovato):
un account che ha solo referenti così non ha chi avvisare, e nella riga
per IT resta fra quelli del canale.

- **Il preavviso**,
  `[REDCap] Primo accesso in scadenza // First sign-in due soon`, per un
  account legato a una riga del registro (`applied_entra_id`, o il nome
  per le righe che non ce l’hanno), abilitato, che ha fra 45 e 58 giorni
  sul calendario di Roma, con la chiave ancora quella della creazione
  (le due date di Entra entro
  [`report_tolerance()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_tolerance.md))
  e nessun primo accesso su un server letto. La data è quella della mail
  delle chiavi,
  [`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md):
  la chiave vale almeno 60 giorni dalla creazione o dall’ultimo reset.
  Un account che IT ha reimpostato ha la sua data, e non riceve il
  preavviso. Non ha bisogno di nessuna configurazione.
- **L’avviso al reset**,
  `[REDCap] Chiave d'ingresso non più valida // Sign-in key no longer valid`,
  quando la regola esterna sugli account mai usati ha sostituito la
  chiave. La fonte sono le righe `D31-AZIONE` del runbook della regola,
  lette dal log con una query nel contesto della risorsa Automation
  ([`rule_log_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_log_read.md),
  gli ultimi sette giorni ogni giorno). Conta un’azione `fatto` sulla
  `password` o sulla disattivazione (`disabilita`), in un giro che non è
  in modo piano
  ([`rule_keys_replaced()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_keys_replaced.md)):
  il runbook sostituisce la password anche a chi disattiva, prima di
  disattivarlo, e per i due gesti scrive una riga sola, `disabilita`.
  Conta anche una `disabilita` fallita col passo
  `disabilita, password gia' cambiata`: la chiave è cambiata e l’account
  è rimasto acceso. Un reset fatto da IT non lascia righe e non dà
  avvisi. Se nello stesso giro la regola ha anche disattivato l’account,
  la voce lo dice. Nella 0.30.0 contava solo la `password`, e i
  referenti degli account disattivati dalla regola non ricevevano
  l’avviso.

Il registro degli avvisi è `avvisi-regola.json` nella `StateDirectory`
(`avvisi-regola.collaudo.json` per un’esecuzione dirottata): una chiave
per avviso mandato a un referente, `reset/<id>/<job>/<referente>` e
`preavviso/<id>/<creazione>/<referente>`, scritta dopo l’invio e potata
dopo 180 giorni: se la mail di un referente non parte, quella dell’altro
resta mandata e si ritenta solo la sua. La finestra di sette giorni si
sovrappone apposta: un giorno perso si recupera al giro dopo, e il
registro ferma il doppio. Un’esecuzione col mese forzato non manda
avvisi.

Nel rapporto a IT, quando c’è e la fonte è configurata, una riga dice
che cosa ha fatto la regola nel mese: chiavi sostituite (comprese quelle
degli account disattivati), account disattivati, licenze tolte, e quanti
dei primi due sono account chiesti col canale. Con la fonte non
leggibile la riga lo dice al posto dei numeri; la riga non fa partire da
sola la mail a IT.

La lettura vuole un ruolo personalizzato con due azioni,
`Microsoft.Insights/Logs/Read` e
`Microsoft.Insights/Logs/AzureDiagnostics/Read`, assegnato all’identità
della macchina sulla sola risorsa Automation. Con la sola azione della
tabella `AzureDiagnostics` la lettura risponde 403: è la prova del
2026-11-30 dalla macchina. Senza le due variabili qui sotto la lettura è
spenta e la 0.30.0 si comporta come la 0.29.1 più il preavviso. Con le
variabili, una lettura che non riesce (il permesso che manca, la rete,
una risposta che non si legge o che il servizio dice parziale) è
`REGOLA_NON_LEGGIBILE` in `errori`, il resto del rapporto procede e la
lavorazione esce con 1 come per ogni altro codice: le variabili si
scrivono dopo aver assegnato il permesso. Gli altri tre codici sono
degli avvisi: `REGOLA_AVVISI_ILLEGGIBILI` (il registro non si legge, o
ha un valore che non è la data di un invio, e nessun avviso parte),
`REGOLA_AVVISI_NON_SCRITTI` (il registro non si scrive dopo un invio:
quell’avviso può partire due volte) e `REGOLA_AVVISI_IMPREVISTO` (un
errore che il codice non prevedeva: il rapporto prosegue e lascia il suo
record, senza gli avvisi del giorno, e quelli già partiti sono nel
registro). Gli avvisi del giorno, con tipo, referente, quante persone ed
esito, vanno nel journal dopo la riga `avvisi della regola:`, mai nel
record.

### Le variabili, e il mese forzato

| Variabile | Che cosa porta | Se manca |
|----|----|----|
| `UBEP_RAPPORTO_POSTA` | `1` perché mandi | calcola e lascia il record, non manda |
| `UBEP_RAPPORTO_POSTA_A` | un indirizzo al posto di ogni destinatario | nessun dirottamento |
| `UBEP_DCR_RAPPORTO` | la regola di raccolta del rapporto | il record non si emette |
| `UBEP_STREAM_RAPPORTO` | il flusso della sua tabella | idem |
| `UBEP_REGOLA_RISORSA` | il resource id dell’account Automation della regola, `/subscriptions/<sottoscrizione>/resourceGroups/<gruppo>/providers/Microsoft.Automation/automationAccounts/<account>` | nessun avviso al reset, nessuna riga a IT |
| `UBEP_REGOLA_RUNBOOK` | il nome del runbook della regola, `<runbook>` | idem |

Le due della posta non sono quelle del giro: un dirottamento acceso per
collaudare il rapporto dirotterebbe anche gli esiti del canale.
Mittente, risposte, copia, Key Vault, endpoint di Graph e punto di
raccolta sono invece quelli che le altre lavorazioni già leggono; la
cartella del registro degli invii la passa systemd in `STATE_DIRECTORY`.

**Il mese si forza con un argomento, `--mese AAAA-MM`**, e non con una
variabile: l’unità del timer non passa argomenti, quindi un mese forzato
non può restare acceso per sbaglio nel file d’ambiente che le tre
lavorazioni condividono. Serve all’esecuzione a mano del collaudo, per
mostrare un mese che di norma non è ancora finito. Tre regole lo
accompagnano:

- **né un’esecuzione col mese forzato né una dirottata scrivono nel
  registro degli invii vero**: scritto, un collaudo a fine ottobre
  farebbe risultare mandato ottobre, e il primo novembre non partirebbe
  niente. Un’esecuzione dirottata sul mese dell’orologio tiene un
  registro suo, `AAAA-MM.collaudo.json`, così anche il timer di un
  collaudo manda una volta e non ogni giorno; una col mese forzato non
  scrive niente; con la posta spenta non c’è niente da scrivere;
- con la posta accesa, il mese forzato **vuole il dirottamento**: senza,
  i rapporti di un mese non finito andrebbero ai referenti veri, e la
  lavorazione si ferma prima di leggere qualunque cosa;
- un’esecuzione forzata riporta `in_ritardo` falso: parla di un altro
  mese, e la prossima esecuzione del timer dice com’è quello vero.

### Il record e gli allarmi

Il record va nella **sua tabella**, non in quella del giro né in quella
dell’osservatore, per la ragione del §5: le loro regole leggono l’ultimo
record senza chiedersi chi l’abbia scritto. Porta conteggi e codici, mai
una persona. Le colonne sono quelle di
[`report_record()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_record.md);
tre sono da capire prima di leggere un allarme:

- `referenti` conta i rapporti del mese, quello a IT compreso: quelli
  dovuti oggi e quelli che il registro degli invii dice partiti nei
  giorni prima;
- `mese_completo` è vero quando `gia_mandati + mandati` fa `referenti`,
  sui dovuti della lettura di oggi o, in un giorno che non legge,
  dell’ultima lettura completa. **Vale per il solo mese corrente**: i
  rapporti recuperati contano in `mandati` e `falliti`, ma non in
  `mese_completo`, perché un giro che ne recupera due e manda uno dei
  tre dovuti del mese risulterebbe completo;
- `in_ritardo` si calcola nel pacchetto e non nella query, così lo copre
  un test: dal giorno 2 del mese con il mese non completo, **oppure
  finché resta un mese perso non recuperato**. Dalla 0.24.0 anche dal
  giorno 2 di un mese che non ha mai avuto una lettura intera: senza
  dovuti `referenti` vale 0 e `mese_completo` risulta vero su niente, e
  un mese il cui log di una riga attiva non si legge mai, che l’allarme
  d’assenza non vede, non risultava mai in ritardo.

`giorno_di_invio` resta «oggi è dovuto il rapporto del mese corrente»:
un giro di soli recuperi ha `mandati` sopra zero e `giorno_di_invio`
falso, e una regola che leghi l’uno all’altro lo leggerebbe male.

Dalla 0.23.0 `istanze_non_lette` conta i server a cui si è chiesto
`accounts` senza una lettura, e `voci_senza_accessi` le coppie della
voce 2 elencate per esteso; prima erano zero. Nessuna colonna è nuova:
cambiano i valori, non i nomi, e la regola di raccolta non si tocca. I
codici in `errori` propri del rapporto cominciano per `RAPPORTO_`: il
registro degli invii o i dovuti non letti o non scritti, un registro di
un mese vecchio illeggibile, il mese prima rimasto incompleto.

Dalla 0.26.0 il record ha sei colonne in più, prima di `errori`, tutte
conteggi e mai un indirizzo:

| Colonna | Tipo | Nulla quando |
|----|----|----|
| `soppressioni_lette` | boolean | mai: falsa senza lettura, con una lettura fallita, con registro o anagrafica non letti |
| `soppressa_casella_it` | boolean | liste non lette, `UBEP_POSTA_COPIA` vuota |
| `soppressi_referenti` | int | `soppressioni_lette` falso |
| `soppressi_recapiti` | int | `soppressioni_lette` falso |
| `soppressi_recapiti_nuovi` | int | `soppressioni_lette` falso |
| `bloccati_nuovi` | int | `soppressioni_lette` falso |

Una colonna nulla è `null` nel record, non `NA`. Le colonne vanno nella
tabella e nel flusso della regola di raccolta prima del pacchetto.

Tre regole, più quattro dalla 0.26.0, con la forma di quelle del canale
e i nomi nel foglio dei parametri:

- **nessuna esecuzione ha letto registro e anagrafica nelle ultime 26
  ore** (gravità 1): la lavorazione non è partita, è morta prima di
  emettere, o non riesce a leggere. Guardare lo stato dell’unità e il
  suo journal; se il record c’è, `errori` dice quale lettura è mancata;
- **l’ultimo record non porta tutte le colonne** (gravità 1): come per
  le altre lavorazioni, o la regola di raccolta non conosce una colonna
  nuova o la lavorazione è indietro rispetto al pacchetto;
- **il rapporto del mese è in ritardo** (gravità 2): dal giorno 2
  qualche rapporto non è partito, o resta un mese perso non recuperato.
  Prima cosa, `posta`: con la posta spenta è l’atteso. Poi `falliti` ed
  `errori`, e sullo standard error della lavorazione la tabella dei
  rapporti, uno per riga con mese, destinatario, forma ed esito. Si
  richiude da sé quando l’ultimo è partito, recuperi compresi: il primo
  giro che riesce a mandare manda anche i mesi persi. Un mese rimasto
  indietro che non si recupera lo dice
  `RAPPORTO_MESE_PRECEDENTE_INCOMPLETO` in `errori`;
- **la casella di IT è in soppressione** (gravità 1, dalla 0.26.0,
  `soppressa_casella_it` vero sull’ultimo record): le copie a IT e la
  mail a IT non arrivano. Nel journal del rapporto, dopo la riga
  `soppressioni:`, lista, data e motivo; capita la causa, si toglie
  l’indirizzo dalla lista nella console di SendGrid;
- **un referente è in soppressione** (gravità 2, `soppressi_referenti`
  sopra zero): chiavi, esiti e rapporti non gli arrivano. Stessa
  procedura, con il referente;
- **un recapito di una persona è entrato in soppressione** (gravità 2,
  `soppressi_recapiti_nuovi` sopra zero): un benvenuto o una mail di
  accesso persi nel giorno prima della lettura. Si correggono il
  recapito con il referente, o la richiesta si revoca, e poi si toglie
  l’indirizzo dalla lista; IT scrive alla persona ciò che non ha
  ricevuto;
- **le soppressioni non si sono lette** (gravità 2, `soppressioni_lette`
  falso): chiave assente o rifiutata, liste lette a metà, oppure
  registro o anagrafica non letti (in quel caso suona anche la prima
  regola di questo elenco). Il codice in `errori` e il journal dicono
  quale; senza codice, la chiave manca dall’inventario o dal Key Vault.

Casella di IT e referenti sono uno stato: la regola resta accesa finché
l’indirizzo è in lista. Il recapito di una persona è un evento: la
regola scatta il giorno dopo il rimbalzo e si richiude da sola; chi
resta in soppressione lo elenca il rapporto mensile per IT. Una colonna
nulla tace in tutte e quattro: lo coprono `soppressioni_lette` falso e
la regola sul record incompleto, che dalla 0.26.0 chiede anche
`soppressioni_lette` e va posata dopo il primo record che la porta.
`bloccati_nuovi` non ha una regola: si vede solo nel record.

### La forma del rilascio

**La 0.23.0 tocca il modulo, e l’ordine è il vincolo più costoso da
sbagliare.** Nessun dizionario da importare, e giro e osservatore si
chiamano come prima, ma il pacchetto e il modulo cambiano insieme, e il
modulo non può andare avanti: un modulo al contratto 4 risponde 4 anche
allo stato e alle scritture, e un client della 0.22.0 (che legge 1, 2,
3) rifiuterebbe ogni risposta, e il canale smetterebbe di applicare. In
quest’ordine:

1.  **il pacchetto 0.23.0 sulla macchina, con la lavorazione del
    rapporto in `/opt`**, prima di tutto, e insieme: la lavorazione
    nuova ora legge l’inventario delle istanze col modulo e i loro
    segreti, come il giro, e si ferma se l’inventario non ne elenca;
    quella vecchia, con il pacchetto nuovo, passerebbe un elenco di
    server vuoto, e ogni server risulterebbe «assente dall’inventario
    delle istanze col modulo», un motivo falso che andrebbe a IT per
    tutto il mese. La nuova non parte col pacchetto vecchio. L’unità e
    il timer giornaliero restano come sono. Il client accetta il 4 e il
    rapporto chiama `accounts`. Con i moduli ancora al 3 il canale e
    l’osservatore lavorano come prima, e il rapporto vede ogni server
    come «modulo non aggiornato» senza fallire: un rapporto partito in
    questo intervallo ha già la forma nuova (scadenze, oggetto, voce 1
    per server) con le coppie della voce 1 lette da Entra e dette tali,
    la voce 2 «non controllata» e a IT l’elenco dei server. Verifica: un
    giro del canale e una lettura dell’osservatore puliti;
2.  **il modulo 0.23.0** (l’archivio di
    [`build_redcap_module()`](https://ubesp-dctv.github.io/ubep.azure/reference/build_redcap_module.md))
    sulle istanze accese, con *Change Version* dal Control Center,
    **prima su una**, verificando che il segreto condiviso resti, poi
    sulle altre. **I banchi spenti restano al 3**: il rapporto li vede
    come server non letti, e non c’è niente da correggere. La prima
    chiamata vera di `accounts` su un modulo posato è la prima
    esecuzione del suo ramo (non eseguibile fuori da REDCap): zero nomi
    deve dare 200 con la lista vuota, un nome noto 200 con la sua voce,
    oltre 500 nomi 400;
3.  **un’esecuzione a mano col mese forzato e la posta accesa ma
    dirottata**, per leggere il record e le mail. Col mese forzato, non
    con il solo dirottamento: un giro dirottato ma non forzato scrive il
    vero `AAAA-MM.dovuti.json` del mese, che diventerebbe un punto di
    partenza del recupero;
4.  **un allarme da controllare**: nessuna regola sulla tabella del
    rapporto deve legare `mandati` a `giorno_di_invio`, perché un giro
    di soli recuperi ha il primo sopra zero e il secondo falso;
5.  per ultima la posta: tolto il dirottamento, `UBEP_RAPPORTO_POSTA=1`.

**La 0.25.0 non tocca il modulo né il dizionario, e l’ordine resta fra
il pacchetto e la lavorazione.** Prima il pacchetto, poi la lavorazione
in `/opt`, che passa gli approvatori di IT a
`provisioning_report(approvers = )`: la lavorazione nuova con il
pacchetto vecchio si ferma sull’argomento sconosciuto (il timer registra
il fallimento e manca il record del giorno), mentre la lavorazione
vecchia con il pacchetto nuovo fa girare il rapporto senza il nome
eseguito delle righe col sigillo mosso, e la mail a IT lo dice riga per
riga. Al ritorno, il contrario. Il record ha le stesse colonne. Il
collaudo col mese forzato si legge dalla posta dirottata: con le righe
tutte `applied` e nessuna ferma non compare nessuna sezione nuova per
IT, e i dovuti e gli N sono quelli di prima, salvo una riga in
`transport_error` passeggero al momento della lettura (entra come ferma)
e una persona il cui nome è stato riscritto e ripristinato (ora è
datata, e può entrare nella voce 1).

**La 0.26.0 non tocca il modulo né il dizionario, e cambia due
lavorazioni e il record del rapporto.** In quest’ordine:

1.  **le sei colonne nuove** in `UbepRapporto_CL` e nel flusso della
    regola di raccolta del rapporto, con i tipi della tabella sopra;
    **la chiave di sola lettura delle soppressioni** nel Key Vault, e il
    nome del suo segreto in `registro.segreto_soppressioni`
    nell’inventario, che il giro e l’osservatore ignorano;
2.  **il pacchetto**, e solo dopo **le due lavorazioni in `/opt`**:
    `dev/runner-canale.R`, che passa al giro `banchi`, e
    `dev/runner-rapporto.R`, che passa `suppressions`. Una lavorazione
    nuova con il pacchetto vecchio si ferma sull’argomento sconosciuto e
    non lascia record (suona l’allarme sull’assenza); la lavorazione
    vecchia del canale con il pacchetto nuovo tratta i banchi come
    produzioni non lette, e un giro con una riga da creare la ferma su
    `TRASPORTO_NOME_NON_VERIFICATO` per quel giro, senza danni; la
    lavorazione vecchia del rapporto col pacchetto nuovo non legge le
    liste, e `soppressioni_lette` è falso;
3.  **un giro e un rapporto a mano**, per leggere i record: il rapporto
    col mese forzato e la posta spenta deve portare le sei colonne
    valorizzate e `soppressioni_lette` vero, e il dettaglio nel journal
    dopo la riga `soppressioni:`;
4.  **per ultime**, dopo il primo record che porta le colonne, le
    quattro regole nuove e quella sul record incompleto del rapporto con
    `soppressioni_lette`: posata prima, scatterebbe su ogni record
    vecchio.

Al ritorno, prima le lavorazioni e poi il pacchetto; colonne, voce
dell’inventario e segreto possono restare, e le regole nuove tacciono
senza dati. Al primo giro, su un registro le cui righe sono tutte
sigillate col sigillo fermo, nessuna revocata e nessuna in attesa di un
account, non cambia nessun esito: nessuna riga si ricostruisce dal log,
nessuna revoca esce sul nome eseguito, e alle produzioni non si chiede
nessun nome. Da contare prima, nel registro: le righe col sigillo mosso,
le revocate e sigillate ferme su un codice di coppia o d’identità, le
righe attive in `absent` o `collision` col sigillo vuoto, e quelle col
sigillo importato che aspettano una creazione, che al primo giro si
fermano su `TRASPORTO_NOME_NON_VERIFICATO`.

**La 0.27.0 tocca il dizionario, non il modulo e non le lavorazioni.**
Il campo `applied_entra_id` è uno solo, quindi due tempi e non l’atto
unico, come per `owned_by`: **prima** il dizionario, con la riga del
campo impacchettata (`request_register`, subito dopo `applied_seal`,
testo, etichetta *Entra account applied*, `@READONLY`, visibile quando è
pieno), poi il pacchetto. La 0.26.0 sul dizionario nuovo incontra
`DIZIONARIO_CAMPO_IN_PIU` e continua; la 0.27.0 sul dizionario vecchio
si ferma su `DIZIONARIO_CAMPO_ASSENTE`. Nessuna colonna nuova nel
record, nessuna lavorazione da sostituire: le due chiamano il pacchetto
come prima. Al ritorno, il pacchetto; il dizionario resta. Al primo giro
le righe sigillate il cui nome eseguito è di un account nato prima del
loro primo sigillo prendono l’`id` dal riempimento, senza posta; il
secondo giro non ne scrive nessuno. L’allarme
`ubep-canale-scrittura-non-registrata` guadagna
`TRASPORTO_ENTRA_ID_NON_REGISTRATO` nella query.

**La 0.31.0 tocca il pacchetto e la lavorazione del giro, non il modulo
né il dizionario né il record.** La chiusura che il giro passa come
`mailer` prende l’argomento `attachments` (la copia in `/opt` di
`dev/runner-canale.R` cambia; quella di `dev/runner-rapporto.R` no, il
rapporto non manda allegati), e il runner del giro verifica i due file
all’avvio. Si installano insieme, a timer fermo, e se l’ordine sbaglia
non nasce un account senza il suo benvenuto: il pacchetto nuovo con la
lavorazione vecchia, che non conosce `attachments`, non crea nessuno
(prima di ogni creazione il giro chiede che il `mailer` prenda
l’argomento e che i file siano gli approvati; se no le righe aspettano
il giro dopo e gli errori portano `TRASPORTO_CREAZIONE_SENZA_POSTA`,
esiti e mail di accesso partono, e la lavorazione esce con stato 1 come
per quel codice); la lavorazione nuova con il pacchetto vecchio si ferma
all’avvio, sulla funzione di verifica che non esiste, e l’allarme
sull’assenza suona. Il record ha le stesse colonne. Al ritorno, la
lavorazione e il pacchetto insieme. Dopo l’installazione, un benvenuto
vero dirottato a IT mostra in Outlook i due allegati e i loro nomi.

## Che cosa questa guida non copre

- **La fine di un account.** Il canale crea gli account (§4, «Una
  persona da creare») ma non li disabilita, non li cancella e non toglie
  gli utenti dalle istanze: su Entra ha solo i permessi di leggere e
  creare utenti. La disabilitazione a fine collaborazione la fa IT, a
  mano. Il confine è nominato invece di taciuto, perché chi cerca «come
  si chiude un account» deve trovare una risposta, e «fuori dal canale»
  è una risposta.

- **Il caricamento in batch delle richieste.** È aperto ai referenti dal
  2026-10-16, con il *Data Import Tool* sul ruolo `referente`, e non ha
  qui una procedura sua perché al canale non ne chiede una. Chi importa
  risulta il creatore delle righe, e ne è il primo proprietario; il giro
  non si fida dei campi che l’import scrive, `owned_by` compreso,
  ricalcola l’esito e trattiene una riga riscritta da chi non ne è il
  proprietario («Una riga cambiata dopo essere stata applicata», §4); la
  posta va al proprietario (§1). Che cosa fare per caricare lo dicono le
  istruzioni per i referenti. IT non carica richieste per conto dei
  referenti: il creatore, e con lui il primo proprietario, risulterebbe
  IT.

- **Quando passare dalla simulazione alla scrittura vera.** Vedi §1: il
  giro del canale simula finché nessuno gli chiede di scrivere per
  davvero, e il confronto fra desiderato e reale è acceso da subito —
  non è più lui l’interruttore, vedi §2. Questa guida non descrive
  quando si decide di girare quell’interruttore, ed è deliberato: una
  procedura scritta è una procedura che qualcuno esegue prima che sia il
  momento.

- **Il cancello sull’ambito delle richieste.** Il pacchetto porta
  [`scope_errors()`](https://ubesp-dctv.github.io/ubep.azure/reference/scope_errors.md),
  che rifiuta una richiesta il cui autore non detiene il permesso
  `user_rights` sul progetto che la richiesta nomina — la regola è che
  il canale non deve permettere a nessuno ciò che non potrebbe già fare
  a mano. Dalla 0.24.0 un permesso con la scadenza dell’utente sul
  progetto già raggiunta vale come nessun permesso: la scadenza di
  REDCap è il primo giorno senza accesso, quindi chi scade oggi è già
  fuori, e la data è quella di Roma del giro, presa una volta da `at`,
  come nella validazione della scadenza di una richiesta. Fa eccezione,
  dalla 0.25.0, la revoca di una riga eseguita su una coppia che
  l’istanza non ha più: si chiude senza il cancello (§4, «La scadenza
  naturale e la revoca di una coppia già tolta»). **È in catena**: il
  giro lo interroga per ogni istanza che ha risposto, e una guardia nega
  qualunque funzione del pacchetto che sappia scrivere su un’istanza
  senza nominarlo. Il cancello si interroga sulle risposte e mai sulle
  assenze, e la distinzione ha una grana precisa. Un’istanza
  irraggiungibile torna con il proprio codice di trasporto — quello che
  riporta
  [`module_state()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_state.md),
  oppure `TRASPORTO_ISTANZA_SENZA_MODULO` o
  `TRASPORTO_SEGRETO_NON_LEGGIBILE` se non è nemmeno stata interrogata;
  una che risponde ma il cui modulo è troppo vecchio per riportare il
  permesso su qualunque riga torna invece
  `TRASPORTO_AMBITO_NON_LEGGIBILE`; dalla 0.29.0 una che ha risposto, ma
  sulla quale il giro non scrive perché la data di Roma è cambiata dopo
  l’inizio, torna `TRASPORTO_GIORNO_CAMBIATO`. In tutti e tre i casi
  rimettono in coda le sole righe già risolte in una coppia, mai una
  dichiarazione di fuori ambito — dire «non sei autorizzato» quando la
  verità è «non ho potuto chiedere» manda a correggere la persona
  sbagliata. **La stessa regola vale una grana più sotto**: una singola
  riga la cui autorizzazione non si lascia risolvere — un ruolo
  cancellato sotto di lei, su un’istanza che altrove risponde — torna
  `TRASPORTO_PERMESSO_NON_LEGGIBILE` e rientra in coda. È rifiutata
  comunque, perché l’alternativa sarebbe allargare l’accesso proprio nel
  momento in cui il canale ha smesso di poterlo vedere; ma il rifiuto è
  indirizzato a chi può ripararlo. Chi ha compilato quella richiesta
  l’ha compilata bene e potrebbe benissimo detenere il permesso: ciò che
  è rotto sta nella tabella dei diritti di REDCap, dove arriva IT e non
  lui.

  La guardia ha un’eccezione dichiarata: lo strumento di conformità
  ([`run_conformance_check()`](https://ubesp-dctv.github.io/ubep.azure/reference/run_conformance_check.md)),
  che non legge il registro e non ha un richiedente su cui interrogare
  il cancello — la regola che il cancello applica («il richiedente
  avrebbe potuto concederlo a mano») non si pone per uno strumento che
  un operatore lancia a mano contro un progetto di conformità dedicato,
  mai su dati derivati dal registro. Dirlo qui evita di promettere una
  garanzia più larga di quella che il codice mantiene: una guardia
  descritta come più ampia di quanto sia viene creduta più di quanto
  meriti.
