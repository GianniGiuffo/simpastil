# Simpastil Lab per Android

Fork sperimentale di [Simpastil 1.3.0](https://github.com/LucaPisl/simpastil/tree/4fde3a8), modificato il 29 dicembre 2026. Codice della variante sul [ramo lab](https://github.com/GianniGiuffo/simpastil/tree/lab), con la stessa [licenza AGPL](LICENSE). I link alle release nel README originale rimandano all'app di partenza.

## Prova offline

1. Installa l'APK **Simpastil Lab** firmato. Android lo identifica come `com.giannigiuffo.simpastil.lab`. Ha icona, spazio dati, autorizzazioni e firma separati. Se Android propone di aggiornare l'app originale, interrompi l'installazione e verifica il file scelto.
2. Al primo avvio scegli **On this device**. Usa un profilo e una routine fittizi. Evita di collegare Lab al server abituale o importare un backup reale. Gli avvisi delle due app restano indipendenti.
3. In **Settings → Reminders** consenti le notifiche, controlla i permessi per le sveglie precise e verifica che **Remind me on this device** sia attivo e che la persona di prova sia inclusa. Per vedere nomi e pulsanti nel widget scegli **Full details**. Attiva **Record missed doses** e imposta **Record as missed after**. Attiva **Repeat reminders** e scegli **Repeat every**. Tocca il valore per inserire i minuti. La schermata mostra un'anteprima.
4. Per una prova breve scegli una soglia di 6 minuti, ripetizioni ogni 2 minuti e un orario futuro. Verifica gli avvisi all'orario previsto, a +2 e +4 minuti. Non è previsto un richiamo a +6. Ripeti il test con una nuova dose fittizia e registrala subito per verificare la cancellazione dei richiami.

<img src="docs/images/lab-reminders.png" width="320" alt="Schermata dei promemoria con soglia di 60 minuti e richiami a 15, 30 e 45 minuti">

I richiami sono disattivati all'inizio. Attivandoli si propone un intervallo di 15 minuti, ridotto se necessario. L'intervallo vale per le dosi programmate con promemoria attivi. Per esempio, con una soglia di 60 e un intervallo di 15, gli avvisi sono a 0, 15, 30 e 45 minuti. Gli intervalli partono sempre dall'orario programmato. Se la soglia è minore o uguale all'intervallo, la schermata chiede di ridurlo e non vengono generati richiami. **Snooze** mantiene la sua impostazione separata.

Una dose registrata come assunta, saltata o mancata non genera altri richiami al ricalcolo. Android può ritardare la consegna. L'app programma gli avvisi più vicini entro i limiti del sistema e aggiorna la coda durante i successivi ricalcoli. Il controllo automatico delle dosi mancate può scrivere lo stato **Missed** al successivo passaggio in background o alla riapertura. I richiami si fermano comunque prima della soglia. Usa questa versione solo per prove.

## Widget 4 × 1

Dal selettore dei widget di Android scegli **Simpastil Lab**. Il launcher decide l'ingombro effettivo e consente di ridimensionarlo. La lista scorre verticalmente e mostra prima le dosi in attesa. Il nome e l'orario aiutano a distinguere le righe.

- **○ Take** registra subito la dose selezionata. Solo il pulsante modifica lo stato.
- **✓ Undo** annulla la registrazione e riporta la dose in attesa. Dopo il primo tocco la riga può spostarsi in fondo alla lista. Verifica il nome prima di premere di nuovo.
- Il pulsante di annullamento compare solo per un'assunzione verificabile, effettuata partendo dallo stato in attesa. Dosi al bisogno, saltate, mancate e dati storici senza un evento verificabile restano consultabili senza interruttore.
- In modalità privata o con un'istantanea scaduta il widget richiede di aprire l'app.

## Backend del fork

La prova locale non richiede un server. Il ramo comprende il contratto condiviso, l'API, la convalida e la [migrazione PostgreSQL 0036](server/src/db/migrations/0036_lab_repeat_reminders.sql). La migrazione estende il vincolo sulle chiavi di `account_settings` e lascia inalterate le righe esistenti. L'API accetta `reminders.repeatMinutes` come intero da 0 a 1438. Zero disattiva la ripetizione. La soglia delle dosi mancate rimane specifica del dispositivo. Gli avvisi sono programmati sul telefono.

Per un futuro collaudo connesso prepara una nuova installazione dal ramo lab secondo [DEPLOYMENT.md](DEPLOYMENT.md). Usa un database vuoto e un nuovo progetto Compose, credenziali, certificati, volumi, percorsi di backup e URL propri. Evita i valori predefiniti destinati alla produzione. Per esempio, su un host di prova Linux il comando seguente prepara solo i file, senza avviare container. Sostituisci il dominio e il percorso del certificato con quelli di prova.

```bash
bash scripts/init-deploy.sh --domain lab.example.net --project simpastil-lab \
  --secrets-dir /secure/simpastil-lab --backup-dir /secure/simpastil-lab-backups \
  --tls host-proxy --cert /secure/lab-tls/fullchain.pem --https-port 34858
```

Prima di qualsiasi avvio imposta in quel nuovo `compose.env` anche `SIMPASTIL_VERSION=1.3.0-lab.1` e una sottorete libera, per esempio `SIMPASTIL_SUBNET=10.200.8.0/24`. Verifica il risultato con `docker compose --env-file /secure/simpastil-lab/compose.env config --quiet`. Il proxy deve esporre HTTPS solo sulla rete privata e inoltrare alla porta locale dell'API. Evita collisioni fra la porta del proxy e quella dell'API. Per un ambiente connesso il server deve supportare le dosi mancate e il ledger deve essere attivo. La [procedura di attivazione](DEPLOYMENT.md#appendix-medication-ledger-activation) è separata e irreversibile.

## Build e verifiche

Il [workflow Lab](.github/workflows/lab.yml) compila un APK universale senza chiavi su GitHub Actions ed esegue i test del contratto e dell'API su PostgreSQL temporaneo. Per l'installazione occorre firmare localmente l'artefatto con `apksigner` e verificarlo con `apksigner verify --verbose --print-certs`. Conserva la stessa chiave Lab fuori dalla repo per i futuri aggiornamenti. Il controllo facoltativo delle versioni GitHub presente nell'app è disattivato di default e punta ancora alle release ufficiali. Per aggiornare Lab usa sempre una build del fork.

Per ripetere i test del client con la versione Flutter di `.fvmrc` esegui da `flutter_app` i comandi seguenti.

```bash
flutter pub get --enforce-lockfile
flutter test test/core/notifications test/core/doses/auto_miss_sweeper_test.dart \
  test/core/settings test/core/projections/projection_command_id_test.dart \
  test/core/widget/protected_widget_publication_test.dart test/core/projections/reminder_planning_test.dart \
  test/core/widget/headless_care_action_test.dart test/core/widget/widget_action_handler_test.dart \
  test/core/widget/widget_snapshot_test.dart test/core/projections/reminder_projection_test.dart \
  test/core/medication/medication_repository_test.dart \
  test/features/settings/presentation/settings_screen_test.dart
```
