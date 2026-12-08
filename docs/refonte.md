# Plan de refonte

Revue complète du code de `main` au commit `a2229ab` (8 décembre 2026), pour [FQF-439](https://linear.app/pole-api/issue/FQF-439/ts-le-code-de-lapplication-a-un-plan-de-refonte-tire-dune-revue).

Ce document décrit les quatre parcours de l'application, dit où chacun est difficile à suivre, propose l'organisation visée et découpe la refonte en tickets. Il ne change aucun code.

Règles de la refonte, décidées sur FQF-439 :

- Aucun ticket de refonte ne commence avant l'approbation de ce document.
- Chaque ticket de refonte garde l'application identique pour le parent et pour les collectivités : les scénarios Cucumber existants restent verts sans changement.
- Un ticket qui change ce que voit le parent (comme FQF-227) reste un ticket à part, pas un ticket de refonte.

Les références au code donnent la classe et la méthode, pas le numéro de ligne.

## Vue d'ensemble

```
Parent ──► CollectivitiesController ──► FranceConnect ──► SessionsController ──► ShipmentsController ──► HubEE
                                                            │ API Particulier                                  │
DataPass ──► Api::DatapassWebhooksController ──► SetupCollectivityJob ──► HubEE (référentiel) + Collectivity  │
                                                                                                               │
Tâches planifiées (GoodJob cron) : statuts HubEE ◄── notifications ◄──────────────────────────────────────────┘
                                   abonnements HubEE, communes geo.api, purges
Autres services ──► Api::CollectivitiesController, Api::FrontalController
```

Taille : environ 2 300 lignes de Ruby dans `app/` et `lib/`. L'application est petite. La difficulté n'est pas le volume, mais l'état du parent, qui passe par plusieurs chemins.

Lus, sans rien à signaler pour la refonte : les pages statiques de `HomeController`, `ErrorsController#auth_failure`, `SiretValidator`, `ApplicationMailer`, `ApplicationHelper`, `HubEE::Api::Response`, `HubEE::Base` (base de `HubEE::AdminApi` et `HubEE::Auth`), les classes de base (`BaseInteractor`, `BaseOrganizer`, `ApplicationJob`, `ApplicationRecord`), `lib/tasks/cucumber.rake`, le démarrage JavaScript (`app/javascript/application.js`, `app/javascript/controllers/application.js`, `app/javascript/controllers/index.js`), les vues hors `shipments/new.html.erb`.

## 1. Parcours du parent

### Le chemin

1. `GET /collectivites?q=…` : `CollectivitiesController#index` cherche avec `Collectivity.search` (communes servies, `ServedCommune.normalize`).
2. `GET /collectivites/:siret/me_connecter` (ou `/collectivites/:siret`, l'adresse du QR code) : `CollectivitiesController#show`. Avant l'action, `move_params_to_session` écrit le numéro de dossier et le lien de retour du portail dans `PortalSession`, puis `session[:siret]`.
3. Le formulaire de la page poste sur `/auth/france_connect` (OmniAuth, `config/initializers/france_connect_middleware.rb`). FranceConnect revient sur `/callback`.
4. `SessionsController#create` écrit l'identité FranceConnect dans la session, appelle API Particulier (`GetFamilyQuotient` → `ApiParticulier::QuotientFamilial::V2`), écrit le quotient familial, puis ferme la session FranceConnect (`ApplicationController#end_france_connect_session`). FranceConnect revient sur `/logout-callback` (`SessionsController#fc_callback`), qui redirige vers `session["return_to"]`.
5. `GET /collectivites/:siret/envoyer_mes_donnees` : `ShipmentsController#new` montre la page de relecture.
6. `POST /collectivites/:siret/shipments` : `ShipmentsController#create` appelle `StoreQuotientFamilial` (section 3), remet la session à zéro (`ApplicationController#reset_session_for_next_person`), puis redirige vers la confirmation ou la page d'erreur.
7. `GET /collectivites/:siret/confirmation/:reference` : `ShipmentsController#show`.

Couvert par : `sélectionner_une_commune.feature`, `france_connexion.feature`, `transmettre_mes_informations.feature`, `envoyer_mes_donnees_sans_quotient_familial.feature`, `api_errors.feature`, `auth_errors.feature`.

### Points difficiles à suivre

**P1. La session est un ensemble de clés à plat, écrites et effacées à six endroits.** Seule la clé `portals` passe par un objet, `PortalSession` (FQF-438). Les autres clés sont écrites et effacées une par une :

| Clé | Écrite par | Effacée par |
|---|---|---|
| `portals` | `PortalSession#write` | `reset_session_for_next_person` (garde le lien de retour) |
| `siret` | `CollectivitiesController#move_params_to_session` | `reset_session_for_next_person` |
| `raw_info`, `france_connect_token`, `state` | `SessionsController#create` | `reset_session_for_next_person`, `end_france_connect_session` (le jeton seul) |
| `france_connect_token_hint` | `SessionsController#create` | `end_france_connect_session` |
| `quotient_familial` | `SessionsController#create` | `SessionsController#create` (`session.delete`, avant l'appel à API Particulier), `reset_session_for_next_person` |
| `shipment_key` | `SessionsController#create` (remplacée à chaque connexion réussie) | `reset_session_for_next_person` |
| `return_to` | `end_france_connect_session` | `SessionsController#fc_callback` |

La déconnexion (`SessionsController#destroy`) efface tout par `reset_session`. Pour savoir ce que contient la session à un moment donné, il faut lire toutes ces méthodes. FQF-223 et FQF-417 sont deux bugs de ce type : une donnée du parent précédent restait en session.

**P2. `Current` est rempli à chaque requête, puis recopié.** `ApplicationController#set_up_current_data` appelle `SetupCurrentData`, qui lit la session et les paramètres et construit 8 attributs (`User`, `PivotIdentity`, l'identité brute, le quotient familial, la collectivité, le numéro de dossier, le lien de retour, la clé d'envoi). `SessionsController#create` l'appelle encore une fois après avoir écrit la session, et une troisième fois quand le quotient familial est trouvé. Ensuite, chaque contrôleur passe ces valeurs à la vue par un autre chemin :

- `ShipmentsController#new` pose `@pivot_identity_facade` et `@quotient_familial_facade` (deux facades).
- `ShipmentsController#set_collectivity` pose `@collectivity` (un `CollectivityDecorator` autour de `Current.collectivity`).
- `ShipmentsController#show` lit `Current.redirect_uri` et le copie dans `@redirect_uri`.
- `ShipmentsController#create` passe 7 attributs de `Current` à l'organizer.
- `layouts/_header.html.erb` lit `Current.user` directement.
- `ErrorsController#show` et `ApplicationController#set_up_browser_title` lisent `Current.collectivity`.

C'est la remarque de Loïc sur [formulaire-qf#433](https://github.com/etalab/formulaire-qf/pull/433) : variables d'instance, `Current` et facades en même temps.

**P3. La même réponse FranceConnect donne trois objets.** `session["raw_info"]` devient `PivotIdentity` (`FranceConnect::IdentityMapper`), `User` (`FranceConnect::AuthMapper`) et `original_pivot_identity` (un `slice` du hash brut, envoyé tel quel à la collectivité). Les trois sont reconstruits à chaque requête par `SetupCurrentData`.

**P4. Le quotient familial reste un hash brut, lu à quatre endroits.** `GetFamilyQuotient` lit `detail`, `QuotientFamilialFacade` et `ShipmentData` lisent `quotient_familial.valeur`, `allocataires` et `enfants`, `PivotIdentity#verify_quotient_familial` lit `allocataires`. Le découpage d'une date de naissance (`birthdate_day`, `birthdate_month`, `birthdate_year`) est copié dans `QuotientFamilialFacade`, `ShipmentData` et `PivotIdentity`.

**P5. Des méthodes sont dans le mauvais contrôleur.** `ApplicationController#end_france_connect_session` ne sert qu'à `SessionsController`. `SessionsController#create` contient la logique du retour FranceConnect (appel à API Particulier, écriture de la session, choix de la redirection) : la règle du projet met cette logique dans un organizer.

**P6. L'ordre des filtres de `CollectivitiesController` dépend de `prepend_before_action`.** `set_collectivity` puis `move_params_to_session` doivent passer avant `set_up_current_data`, pour que `Current` voie le SIRET de la page. Rien dans le code ne dit pourquoi.

**P7. Le formulaire de transmission reste hors de Turbo.** `shipments/new.html.erb` a `data: {turbo: false}` depuis sa première version (commit `ab0dc8f`, juin 2024), et le commit ne dit pas pourquoi. Ce formulaire a toujours posté sur `ShipmentsController#create`, qui répond par une redirection vers nos propres pages (confirmation ou erreur), avant comme après [formulaire-qf#433](https://github.com/etalab/formulaire-qf/pull/433) ; c'est le formulaire de `collectivities/show.html.erb` qui part vers FranceConnect. Rien dans le code actuel n'impose donc `turbo: false` à la transmission. Le double envoi est fermé côté serveur (colonne `session_key` unique sur `Shipment`, `StoreQuotientFamilial`) ; le contrôleur Stimulus `submit_once` ([formulaire-qf#434](https://github.com/etalab/formulaire-qf/pull/434)) n'apporte que le confort du bouton désactivé. Avec Turbo, `data-turbo-submits-with` fait la même chose sans JavaScript à nous. Point d'attention : les scénarios Cucumber tournent sans JavaScript (rack_test, aucun scénario `@javascript`) ; ils restent verts quoi que fasse Turbo. Ils ne prouvent donc ni le bouton désactivé, ni le retour arrière après la confirmation (`no_store` et le contrôleur `reload_when_restored`), alors que Turbo a son propre cache de pages. Ce ticket se prouve dans un vrai navigateur : deux appuis sur « Transmettre », puis un retour arrière après la confirmation.

## 2. Habilitations DataPass

### Le chemin

1. `POST /api/datapass/webhook` : `Api::DatapassWebhooksController#create` vérifie la signature HMAC du corps brut (`HubSignature`). Pour l'événement `approve`, il lance `SetupCollectivityJob`.
2. `SetupCollectivityJob#perform` échoue si le demandeur n'a pas de téléphone : le job reste en échec dans GoodJob, pour être relancé à la main.
3. `DatapassWebhook::SetupCollectivity` enchaîne `CreateHubEEOrganization` et `CreateHubEESubscription` (référentiel HubEE, par `HubEE::AdminApi` et `HubEE::Auth`), puis `CreateCollectivity`. Les données de la collectivité viennent de l'INSEE (`Organization` → `INSEESirenePublic::Api`). Une collectivité nouvelle est créée `inactive`.
4. Toutes les heures, `SyncCollectivityStatusesJob` → `SyncCollectivityStatuses` met en service les collectivités dont l'abonnement HubEE est actif, et retire les autres.
5. Quand le code COG d'une collectivité change, le callback `after_save_commit` de `Collectivity` lance `SyncServedCommunesJob` (communes servies, depuis `GeoApi::Api`). Le même job tourne chaque nuit pour toutes les collectivités.

Couvert par : `spec/requests/api/`, `spec/organizers/`, `spec/interactors/datapass_webhook/`, `spec/jobs/`. Pas de scénario Cucumber.

### Points difficiles à suivre

**D1. Le parcours est lisible.** Un contrôleur, un job, un organizer de trois interactors. Il ne demande pas de refonte.

**D2. L'organizer capture toutes les erreurs.** `DatapassWebhook::SetupCollectivity` attrape tout `StandardError` hors développement et test, et ne fait que le signaler à Sentry. C'est voulu et écrit dans `CLAUDE.md` : une erreur qui doit laisser le job en échec est levée dans le job, avant l'organizer. À garder tel quel.

**D3. Le nettoyage du téléphone est écrit deux fois.** `gsub(/[\s.-]/, "")` est dans `SetupCollectivityJob#perform` et dans `CreateHubEESubscription#applicant_payload`. Petit ; à traiter si un ticket touche ce code.

**D4. HubEE a deux clients HTTP.** `HubEE::AdminApi` (Faraday, 5 relances, jeton de portée `DATAPASS`) sert au référentiel pendant l'habilitation. `HubEE::Api` (Net::HTTP écrit à la main, sans relance, jeton de portée `OSL`) sert aux dossiers, aux notifications et à la liste des abonnements actifs. Les deux appellent le même hôte, avec deux identifiants. Voir la section 5 : pas de ticket.

## 3. Envoi à HubEE

### Le chemin

1. `StoreQuotientFamilial` ouvre une transaction et enchaîne `InsertShipment` (crée le `Shipment` avec sa `session_key` unique, copiée de `session["shipment_key"]`), `UploadQuotientFamilialToHubEE`, puis `CreateShipment` (écrit les identifiants HubEE sur le `Shipment`). Un deuxième envoi avec la même clé lève `ActiveRecord::RecordNotUnique` : l'organizer retrouve le premier `Shipment`.
2. `UploadQuotientFamilialToHubEE` enchaîne `PrepareQuotientFamilialHubEEFolder` (construit `HubEE::Folder`, `Case`, `Recipient` et trois `Attachment` : JSON, XML et PDF, depuis `ShipmentData`), puis `HubEE::PrepareAttachments`, `CreateFolder`, `UploadAttachments`, `MarkFolderComplete` et `CleanAttachments`. Une `HubEE::Api::Error` est signalée à Sentry et fait échouer l'envoi ; `HubEE::CreateFolder#rollback` supprime le dossier commencé.
3. Retour : toutes les 4 heures, `ReadHubEENotificationsJob` lit les notifications et appelle `ProcessHubEENotification`, qui met à jour `Shipment#hubee_status` et clôt le dossier quand le statut est final.
4. Purge : toutes les heures, `PurgeExpiredShipmentsJob` efface les identifiants HubEE après 30 jours (`Shipment.forget_hubee_ids`) et remplace les envois de plus de 90 jours par un compte mensuel (`Shipment.archive_expired`, `MonthlyShipmentCount`), que lit `HomeController#statistics`. `PurgeExpiredSessionsJob` efface les sessions de plus de 23 heures.
5. Bac à sable : chaque nuit, `PopulateHubEESandboxJob` envoie un dossier de test à chaque abonnement actif, hors production.

Les horaires sont dans `config/initializers/good_job.rb`. Couvert par : `transmettre_mes_informations.feature`, `api_errors.feature`, `spec/organizers/`, `spec/interactors/hubee/`, `spec/jobs/`, `spec/lib/`.

### Points difficiles à suivre

**H1. Le dossier HubEE est décrit deux fois.** `PrepareQuotientFamilialHubEEFolder` construit des objets `HubEE::Folder`, `Case`, `Recipient` et `Attachment`. Ces objets ont une méthode `[]` qui ne sert qu'à `FolderMapper` (gem `hash_mapper`) pour écrire le JSON de HubEE. `FolderMapper` redonne des valeurs par défaut que le code donne déjà : `SI` (défaut de `HubEE::Recipient`) et `FormulaireQF` (passé par `PrepareQuotientFamilialHubEEFolder#process_code`). `HubEE::PdfAttachment` écrit le PDF avec Prawn depuis `ShipmentData#to_s`. Le code de démarche `"FormulaireQF"` est écrit dans cinq classes : `PrepareQuotientFamilialHubEEFolder`, `FolderMapper`, `DatapassWebhook::CreateHubEESubscription`, `HubEE::Notification`, `HubEE::Api`.

**H2. Le bac à sable a son propre chemin.** `PrepareQuotientFamilialHubEEFolder` fait `context.shipment ||= Shipment.new` pour `PopulateHubEESandboxJob`, qui appelle `UploadQuotientFamilialToHubEE` sans `Shipment`. Ce job utilise FactoryBot dans le code de l'application, et il est programmé dans tous les environnements mais ne fait rien en production (`return if Rails.env.production?`).

**H3. `HubEE::Api.session` n'est pas une session.** C'est `HubEE::Api.new`. Les interactors HubEE le rangent dans `context.session`, à côté de la session Rails du parent. Le mot trompe le lecteur du parcours du parent.

**H4. La transaction englobe les appels HTTP.** `StoreQuotientFamilial` garde une transaction ouverte pendant tous les appels à HubEE (jusqu'à 10 secondes par appel, au moins cinq appels). La transaction sert à annuler le `Shipment` quand l'envoi échoue. FQF-227 (envoi en tâche de fond) refait cet enchaînement : ce point se décide avec lui, sans ticket de refonte.

**H5. `ShipmentData` est un contrat public.** Le JSON, le XML et le texte du PDF sont lus par les logiciels des collectivités. Toute refonte qui touche `ShipmentData` garde une sortie identique, octet par octet. Aujourd'hui, `spec/models/shipment_data_spec.rb` fige `#to_h` et `#to_s`, mais pas le XML : le premier ticket qui touche `ShipmentData` commence par un test qui fige aussi `#to_xml`.

**H6. Le parcours de retour est lisible.** `ProcessHubEENotification` est une suite de gardes courtes, qui lisent `HubEE::Notification` et `HubEE::Event`. Pas de refonte.

## 4. Adresses appelées par d'autres services

- `GET /api/collectivites` et `GET /api/collectivites/:code_cog` (`Api::CollectivitiesController#index` et `#show`, `Api::CollectivitiesSerializer`) : publiques, décrites dans `docs/swagger.yaml`.
- `POST /api/collectivites` (`Api::CollectivitiesController#create`) : protégée par le jeton de `Api::ApplicationController#authenticate`. Absente de `docs/swagger.yaml`. Ajoutée en août 2024, avant le webhook DataPass, qui crée maintenant les collectivités.
- `GET /api/frontal` (`Api::FrontalController#index`) : répond `200` sur le serveur frontal, `418` ailleurs. `config/initializers/frontal.rb` met `FRONTAL` à `true` dans le dépôt ; la même variable active le cron GoodJob et l'envoi de mails.
- `POST /api/datapass/webhook` : section 2.

Ces contrôleurs héritent de `ActionController::API` : ils ne passent pas par `SetupCurrentData` ni par la session. Le code est court et lisible. Pas de refonte. Deux questions pour Loïc, en fin de document.

## 5. Code mort et abstraction inutile

Code mort, sans appelant dans `app/`, `lib/` ni `config/` :

- `VerifyFamilyQuotient` et `PivotIdentity#verify_quotient_familial` (avec `birthdate_found_in_allocataires` et ses trois méthodes de date). Seul `spec/models/pivot_identity_spec.rb` les appelle.
- `app/javascript/controllers/hello_controller.js` et la clé `hello` de `config/locales/en.yml`, venus du générateur Rails.

Branches appelées, mais qu'aucun envoi n'atteint :

- Deux branches de `ShipmentData` : le format `v1` de `#names` (`nomPrenom`), car `ApiParticulier::QuotientFamilial::V2` répond toujours `"version" => "v3"` ; et le texte d'erreur de `#quotient_familial_text` pour un quotient familial vide, car `ShipmentsController#require_quotient_familial` arrête un envoi sans quotient familial, et `#to_json`, appelé avant `#to_s`, échouerait sur un quotient familial vide. Seul `spec/models/shipment_data_spec.rb` les atteint.

Abstraction inutile, utilisée mais sans raison d'être séparée :

- `ApiParticulier::QuotientFamilial::Base` : une classe abstraite avec une seule sous-classe, `V2`, qui appelle la version 3 de l'API et répond `"version" => "v3"`. `GetFamilyQuotient` passe par `V2.get`, qui exécute `Base#get`. Les deux classes peuvent n'en faire qu'une, nommée d'après la version appelée.

## 6. Organisation visée

Une seule règle, celle de Loïc sur [formulaire-qf#433](https://github.com/etalab/formulaire-qf/pull/433) et [formulaire-qf#438](https://github.com/etalab/formulaire-qf/pull/438), écrite dans `CLAUDE.md` (« Code style ») : **la session n'est lue que par `SetupCurrentData`, qui range ce qu'elle contient dans `Current` ; ni variable d'instance, ni facade, ni second objet à côté**. Les contrôleurs et les vues lisent `Current` ; un organizer reçoit ces valeurs en arguments, comme aujourd'hui, car un job (`PopulateHubEESandboxJob`, et demain FQF-227) l'appelle sans requête, donc sans `Current`. Les règles du projet restent : la logique dans des organizers et des interactors, jamais dans les contrôleurs ; Rails d'abord.

```
requête du parent
  ├─ before_action : SetupCurrentData lit la session et les paramètres ──► Current
  └─ contrôleur
       ├─ appelle un organizer avec les valeurs de Current ──► interactors ──► clients de lib/
       └─ redirige, ou rend la vue, qui lit Current
```

La règle porte sur la lecture. Chaque valeur de la session a un endroit qui l'écrit, un attribut de `Current` qui la tient, et un endroit qui l'efface :

| Valeur | Écrite par | Tenue par | Effacée par |
|---|---|---|---|
| SIRET choisi (`siret`) | `CollectivitiesController#move_params_to_session` | `Current.collectivity` | `reset_session_for_next_person` |
| Numéro de dossier et lien du portail (`portals`, même format qu'aujourd'hui) | `CollectivitiesController#move_params_to_session` | `Current.portals` (les valeurs de chaque SIRET), `Current.external_id` et `Current.redirect_uri` (celles du SIRET choisi ; le lien en http ou https seulement) | `reset_session_for_next_person`, qui garde le lien du portail |
| Données du parent, sous une seule clé `parent` : identité FranceConnect, quotient familial, clé d'envoi | l'organizer du retour de FranceConnect, qui remplace toute la clé | `Current.user`, `Current.pivot_identity`, `Current.original_pivot_identity`, `Current.quotient_familial`, `Current.shipment_key` | `reset_session_for_next_person` |
| Page où aller après la déconnexion FranceConnect (`return_to`) | `SessionsController#create`, après la remise à zéro | `Current.return_to` | `SessionsController#fc_callback`, qui y redirige |

- **`PortalSession` disparaît.** Sa lecture (`PortalSession#read`) va dans `SetupCurrentData`, qui fait déjà la vérification http/https du lien. Son écriture (`PortalSession#write`) revient dans `CollectivitiesController#move_params_to_session`, la seule action qui reçoit les paramètres du portail : elle fusionne les nouvelles valeurs dans `Current.portals`, sans relire la session, et écrit le résultat sous `portals`. Une valeur vide garde la valeur reçue avant, et les valeurs d'un autre SIRET restent, comme aujourd'hui (`transmettre_mes_informations.feature`). Pour cela, `SetupCurrentData` passe avant `move_params_to_session` : il prend le SIRET dans l'adresse (`:collectivity_id`, ou `:id` sur les pages de `CollectivitiesController`), et dans la session seulement quand l'adresse n'en a pas (retour de FranceConnect, pages d'erreur), et les deux `prepend_before_action` de `CollectivitiesController` (P6) redeviennent des `before_action`. Ce qu'elle garde à la remise à zéro (`PortalSession#kept_after_reset`) va dans `reset_session_for_next_person`, qui réécrit `Current.redirect_uri` sous `portals`. La séparation entre le portail et le parent, apportée par FQF-438, reste : deux clés de session, pas deux objets.
- **Les valeurs FranceConnect d'une seule requête ne vont plus en session.** Le jeton d'accès (pour API Particulier), le jeton d'identité et le `state` (pour l'adresse de déconnexion FranceConnect) ne servent que pendant `SessionsController#create`. L'organizer du retour de FranceConnect les reçoit en arguments : les deux jetons depuis la réponse OmniAuth (`credentials`), le `state` depuis le paramètre `state` de l'adresse de retour. `france_connect_token`, `france_connect_token_hint` et `state` quittent la session, et `end_france_connect_session` ne lit plus la session.
- **`reset_session_for_next_person` garde une seule valeur par son nom : le lien du portail**, pour le bouton « Retourner sur le site de ma collectivité » de la confirmation. Aujourd'hui elle garde aussi `return_to`, car la branche d'échec de `SessionsController#create` écrit `return_to`, puis remet la session à zéro : sans cela, `fc_callback` enverrait le parent sur l'accueil au lieu de la page d'erreur. Comme l'adresse de déconnexion ne lit plus la session, la branche d'échec remet d'abord la session à zéro, puis écrit `return_to`.
- **`QuotientFamilial`**, un objet construit une fois depuis la réponse d'API Particulier, et tenu par `Current.quotient_familial`. Il donne ce que lisent aujourd'hui `QuotientFamilialFacade` et `ShipmentData` ; les dates de naissance sont lues à un seul endroit.
- **`PivotIdentity`** reprend ce que fait `PivotIdentityFacade` (nom complet, phrase de naissance). **`Collectivity#display_name`** remplace `CollectivityDecorator`. Les deux facades et le décorateur disparaissent ; les vues lisent `Current`.
- **Les trois objets de l'identité restent (P3)** : chacun sert un lecteur différent (`User` l'en-tête, `PivotIdentity` la page de relecture, `original_pivot_identity` le fichier envoyé à la collectivité). `SetupCurrentData` les construit une fois par requête.
- **Les variables d'instance qui restent ne viennent pas de la session** : `@shipment`, `@qr_code`, `@results`, `@browser_title`. `CollectivitiesController#set_collectivity` garde `@collectivity` : il lit le SIRET de l'adresse, ne prend qu'une collectivité active et renvoie à la recherche sinon, alors que `Current.collectivity` prend toute collectivité, ou une collectivité vide.
- **Un organizer pour le retour de FranceConnect** (le nom suit les organizers existants) : appel à API Particulier, écriture de la clé `parent`, résultat pour la redirection. Il reçoit l'identité et les jetons de la réponse OmniAuth et le SIRET de `Current.collectivity`, jamais les données du parent tenues par `Current`, qui sont celles du parent précédent tant que la clé `parent` n'est pas remplacée. `SessionsController#create` l'appelle une fois, sans rappeler `SetupCurrentData`, puis redirige. `end_france_connect_session` va dans `SessionsController`.
- **Le dossier HubEE s'écrit lui-même** : `HubEE::Folder` donne le JSON attendu par HubEE ; `FolderMapper` et les méthodes `[]` disparaissent ; le code de démarche est une constante.

Ce qui ne change pas : le parcours DataPass, le retour des notifications HubEE, les adresses de l'API, les clients de `lib/` (sauf le nom `HubEE::Api.session` et la fusion de `ApiParticulier::QuotientFamilial::Base`), `ShipmentData` en sortie. Aucune nouvelle couche (pas de service, pas de presenter) : deux objets de plus (`QuotientFamilial`, l'organizer du retour de FranceConnect), et sept de moins (deux facades, un décorateur, `PortalSession`, `FolderMapper`, `VerifyFamilyQuotient`, `ApiParticulier::QuotientFamilial::Base`).

**Pas de ticket pour un seul client HubEE (D4).** Les deux clients ont deux identifiants et deux portées. Les réunir touche l'envoi du parent pour un gain de lecture faible. À rouvrir si un troisième appel au référentiel HubEE arrive.

## 7. Découpe en tickets

Les tickets sont créés dans Linear après l'approbation de ce document. Chacun garde l'application identique pour le parent et les collectivités ; les scénarios Cucumber restent verts sans changement. Ordre proposé :

| # | Ticket | Ce qu'il retire | Dépend de |
|---|---|---|---|
| R1 | TS — Le code mort du parcours du parent est retiré | `VerifyFamilyQuotient`, `PivotIdentity#verify_quotient_familial`, `hello_controller.js`, la clé `hello` ; `ApiParticulier::QuotientFamilial::Base` fusionnée dans sa sous-classe | — |
| R2 | TS — La session du parent n'est lue que par `SetupCurrentData` (FQF-226 réécrit) | les clés à plat du parent (P1), remplacées par la clé `parent` ; `france_connect_token`, `france_connect_token_hint` et `state` en session ; `session.delete("quotient_familial")` ; les deux appels de `SetupCurrentData` dans `SessionsController#create` ; `PortalSession` ; les lectures de la session hors de `SetupCurrentData` (`end_france_connect_session`, `fc_callback`, `reset_session_for_next_person`) ; les deux `prepend_before_action` de `CollectivitiesController` (P6) ; la logique du contrôleur (P5) | — |
| R3 | TS — Le quotient familial du parent est lu à un seul endroit | `QuotientFamilialFacade` (la page de relecture lit `Current.quotient_familial`, un `QuotientFamilial`), les trois copies du découpage des dates (P4), les deux branches mortes de `ShipmentData` (section 5) ; commence par un test qui fige les sorties de `ShipmentData` (H5) | R1 |
| R4 | TS — Les pages du parent lisent ses données dans `Current` seulement | `PivotIdentityFacade`, `CollectivityDecorator`, les variables d'instance qui recopient `Current` : `@pivot_identity_facade`, `@collectivity` et `@redirect_uri` de `ShipmentsController`, `@collectivity` de `ErrorsController#show` (P2) ; `CollectivitiesController#set_collectivity` garde le sien (section 6) | R2, R3 |
| R5 | TS — Le dossier envoyé à HubEE est décrit à un seul endroit | `FolderMapper`, les méthodes `[]` (y compris `PivotIdentity#[]`, lu seulement par `FolderMapper`), les cinq `"FormulaireQF"`, le chemin du bac à sable (H1, H2), le nom `HubEE::Api.session` (H3) | R3 |
| R6 | TS — Le formulaire de transmission passe par Turbo | `data: {turbo: false}` et le contrôleur `submit_once` (P7) ; prouvé dans un vrai navigateur, pas par Cucumber | — |

Taille attendue : une PR par ticket, de quelques dizaines de lignes (R1, R6) à environ 200 lignes (R2, R4).

Au déploiement de R2, les données du parent d'une session ouverte avec l'ancien format ne sont plus lues : un parent au milieu du parcours repasse par FranceConnect. Les sessions durent 24 heures au plus ; c'est accepté sur FQF-226. Le SIRET, le numéro de dossier et le lien du portail gardent leurs clés et leur format : ils sont encore lus.

### FQF-226 et FQF-227

- **[FQF-226](https://linear.app/pole-api/issue/FQF-226/regrouper-les-donnees-franceconnect-du-parent-sous-une-seule-cle-de) : garder, réécrit en R2.** Une partie de sa proposition est déjà faite sur `main` : le numéro de dossier et le lien du portail sont sous leur propre clé (`portals`, FQF-438), et la session est remise à zéro après chaque envoi, réussi ou non (`reset_session_for_next_person`, FQF-223 et FQF-417). Le reste est à faire, et R2 le fait selon la règle de la section 6 : les données du parent passent sous une seule clé, comme le propose FQF-226, mais sans les jetons et le `state`, qui ne servent que pendant le retour de FranceConnect ; `SetupCurrentData` est le seul lecteur de la session, et `PortalSession`, second lecteur ajouté par FQF-438, disparaît ; la logique sort de `SessionsController#create` dans un organizer, et `SetupCurrentData` n'y est plus rappelé. Le ticket est réécrit sur ce reste.
- **[FQF-227](https://linear.app/pole-api/issue/FQF-227/envoyer-le-quotient-familial-a-hubee-en-tache-de-fond-plutot-que) : garder, à part.** Il change ce que voit le parent (relances de l'envoi), donc il n'est pas un ticket de refonte. Sa description demande d'abord un avis RGPD sur le stockage des données du parent pendant l'envoi. R2 et R3 le rendent plus simple : les données du parent sont alors sous une seule clé de session, lues à un seul endroit, et le quotient familial est un objet. La transaction autour des appels HTTP (H4) se décide avec lui.

## Questions pour Loïc

1. `POST /api/collectivites` a-t-il encore un appelant, depuis que le webhook DataPass crée les collectivités ? Sans appelant, R1 peut le retirer.
2. `config/initializers/frontal.rb` met `FRONTAL` à `true` dans le dépôt. Le déploiement retire-t-il ce fichier sur les serveurs qui ne sont pas le frontal ? Sinon, `Api::FrontalController` répond toujours `200` et le cron tourne sur tous les serveurs.
