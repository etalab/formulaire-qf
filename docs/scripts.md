# Scripts utiles

### Créer une commune de test

Utile notamment pour le setup en sandbox d'un éditeur.

```ruby
# On surcharge la dénomination pour éviter la dénomination INSEE officielle
class NamedOrga < SimpleDelegator
  def denomination
    "Commune test editeur AAA"
  end
end

# Une astuce pratique : utiliser le SIRET d'un établissement de la poste:
# https://annuaire-entreprises.data.gouv.fr/entreprise/la-poste-direction-generale-de-la-poste-356000000#etablissements
organization = NamedOrga.new(Organization.new("35600000038983"))
# Peu importe la valeur tant que c'est rempli
datapass_id = "12345"
# Utiliser son email ou un email jetable (yopmail etc)
collectivity_email = "jean-baptiste.feldis@beta.gouv.fr"
# Pour une commune sans éditeur :
service_provider = {}
# Pour une commune avec éditeur :
service_provider = {
  "id" => "identifiant_editeur_datapass",
  "siret" => "siret_editeur",
  "type" => "editor",
}
# Le demandeur, envoyé à HubEE avec l'abonnement (téléphone obligatoire)
applicant = {
  "email" => collectivity_email,
  "given_name" => "Jean",
  "family_name" => "Dupont",
  "job_title" => "Maire",
  "phone_number" => "01 23 45 67 89",
}

# Créé l'organisation sur HubEE, avec un abonnement FormulaireQF actif, créé la collectivité sur FQF
result = DatapassWebhook::SetupCollectivity.call(datapass_id:, organization:, collectivity_email:, service_provider:, applicant:)
```

### Comprendre et rejouer une création de dossier refusée par HubEE

Quand HubEE refuse la création d'un dossier, l'erreur Sentry « Hubee Error <code> on POST /teledossiers/v1/folders » porte, dans `encrypted_details`, un bloc GPG : le dossier envoyé (identité, sans les pièces jointes) et la réponse de HubEE, coupée à 4 Ko. Il est chiffré pour les clés publiques de `config/gpg/recipients/` et signé par la clé du serveur (`gpg_signing_key` dans les credentials `production` et `sandbox`, moitié publique dans `config/gpg/server_signing_key.asc`). Le serveur ne peut pas le déchiffrer.

```sh
gpg --import config/gpg/server_signing_key.asc   # une fois
gpg --decrypt bloc.asc > ~/details.json          # « Good signature from "Formulaire QF server" »
bin/rails "hubee:replay_folder[$HOME/details.json]"
rm ~/details.json
```

- `details.json` contient l'identité du parent en clair : hors du dépôt, supprimé après l'essai.
- La tâche tourne en développement seulement, contre l'environnement de test de HubEE. Elle crée le dossier, affiche la réponse de HubEE, puis supprime le dossier. Une collectivité sans abonnement dans l'environnement de test y est refusée pour cette raison, pas pour celle de la production.
- Les pièces jointes ne sont pas rejouées.

Si `encrypted_details` vaut `[not sent: encryption failed: <classe>]`, l'erreur est partie sans données :

- `MissingSigningKey` : pas de `gpg_signing_key` dans les credentials ;
- `GpgFailed` : `gpg` a échoué, le plus souvent parce qu'une clé de `config/gpg/recipients/` a expiré (une seule clé expirée fait échouer le chiffrement pour toutes) ;
- `GpgTimedOut` : `gpg` n'a pas répondu en 5 secondes.

Les clés des développeurs viennent de `https://github.com/<login>.gpg`, une par fichier `<login>.asc`, ajoutées ou retirées par PR. La spec `spec/lib/hubee/api/encrypted_details_spec.rb` passe au rouge 30 jours avant qu'une clé expire. Une fois la clé prolongée sur GitHub, `{ curl -sS https://github.com/<login>.gpg; echo; } > config/gpg/recipients/<login>.asc`, puis une PR.
