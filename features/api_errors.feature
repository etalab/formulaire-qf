# language: fr

Fonctionnalité: Gestion des erreurs API
  Contexte:
    Etant donné l'existence de la collectivité de Majastres
    Et que hubee peut recevoir un dossier
    Et que je me rends sur la page d'accueil
    Et que je clique sur le premier "Débuter la démarche"
    Et que je cherche "Majastres"
    Et que je clique sur "Majastres"

  Scénario: L'envoi de mes données à hubee a échoué
    Sachant que j'ai un compte sur FranceConnect
    Et que j'ai un quotient familial CAF sans enfants via France Connect
    Et que l'envoi d'un dossier à hubee échouera
    Et que je clique sur "S'identifier avec FranceConnect"
    Quand je clique sur "Transmettre mes données à Majastres (04)"
    Alors la page contient "L'envoi de votre quotient familial à votre collectivité n'a pas fonctionné"
    Et la page contient "Une erreur est survenue"
    Et la page contient "Votre attestation MSA sur le site de la MSA"
    Et la page contient "Votre attestation CAF avec le Guide CAF : Télécharger une attestation depuis Mon Compte (PDF, 309 Ko)"
    Et la page contient "Un rapport d'erreur a été transmis"
    Et la page ne contient pas "Durée restante"
    Et la page contient "Ce problème est peut-être passager"
    Et la page contient "Réessayer l'envoi"

  Scénario: Après un échec de l'envoi, je réessaie depuis la page de ma collectivité
    Sachant que j'ai un compte sur FranceConnect
    Et que j'ai un quotient familial CAF sans enfants via France Connect
    Et que l'envoi d'un dossier à hubee échouera
    Et que je clique sur "S'identifier avec FranceConnect"
    Et que je clique sur "Transmettre mes données à Majastres (04)"
    Quand je clique sur "Réessayer l'envoi"
    Alors la page contient "Je m'identifie via FranceConnect"
    Et la page contient "Transmission du quotient familial et des données d'identité à Majastres (04)"

  Scénario: En rechargeant la page d'erreur après un échec de l'envoi, je ne peux plus réessayer
    Sachant que j'ai un compte sur FranceConnect
    Et que j'ai un quotient familial CAF sans enfants via France Connect
    Et que l'envoi d'un dossier à hubee échouera
    Et que je clique sur "S'identifier avec FranceConnect"
    Et que je clique sur "Transmettre mes données à Majastres (04)"
    Quand je recharge la page
    Alors la page contient "Une erreur est survenue"
    Et la page ne contient pas "Réessayer l'envoi"

  Scénario: HubEE ne répond pas
    Sachant que j'ai un compte sur FranceConnect
    Et que j'ai un quotient familial CAF sans enfants via France Connect
    Et que hubee ne répond pas
    Et que je clique sur "S'identifier avec FranceConnect"
    Quand je clique sur "Transmettre mes données à Majastres (04)"
    Alors la page contient "L'envoi de votre quotient familial à votre collectivité n'a pas fonctionné"

  Scénario: Je n'ai pas de données de quotient familial ni chez la CAF ni chez MSA
    Sachant que j'ai un compte sur FranceConnect
    Et que je n'ai pas de données de quotient familial ni chez la CAF ni chez MSA
    Quand je clique sur "S'identifier avec FranceConnect"
    Alors la page contient "Une erreur est survenue"
    Et la page contient "L'allocataire n'est pas référencé auprès des caisses éligibles."
    Et la page contient "Votre attestation CAF avec le Guide CAF : Télécharger une attestation depuis Mon Compte (PDF, 309 Ko)."
    Et le lien "Guide CAF : Télécharger une attestation depuis Mon Compte (PDF, 309 Ko)" mène à "https://www.caf.fr/sites/default/files/medias/cnaf/Aides_et_demarches/Mes-demarches/Fiches-pratiques/Telecharger-une-attestation-dans-Mon-Compte.pdf"
    Et la page contient "Votre attestation MSA sur le site de la MSA."
    Et la page ne contient pas "Un rapport d'erreur a été transmis"
    Et la page ne contient pas "Réessayer l'envoi"

  Scénario: Après un quotient familial introuvable, la personne suivante ne voit pas le nom du parent
    Sachant que j'ai un compte sur FranceConnect
    Et que je n'ai pas de données de quotient familial ni chez la CAF ni chez MSA
    Quand je clique sur "S'identifier avec FranceConnect"
    Alors la page contient "L'allocataire n'est pas référencé auprès des caisses éligibles."
    Et FranceConnect a terminé ma session
    Et la page ne contient pas "Johnny Paul René TESTMAN"
    Et la page ne contient pas "Se déconnecter"

  Scénario: Mes données de quotient familial sont indisponibles via France Connect auprès de la CNAF
    Sachant que j'ai un compte sur FranceConnect
    Et que mon quotient familial via France Connect est indisponible auprès de la CNAF
    Quand je clique sur "S'identifier avec FranceConnect"
    Alors la page contient "Une erreur est survenue"
    Et la page contient "La récupération de votre quotient familial via FranceConnect n'a pas fonctionné"
    Et la page contient "Le dossier allocataire n'a pas été trouvé auprès de la CNAF."
    Et la page contient "Votre attestation CAF avec le Guide CAF : Télécharger une attestation depuis Mon Compte (PDF, 309 Ko)."
    Et la page contient "Votre attestation MSA sur le site de la MSA."
    Et la page ne contient pas "Un rapport d'erreur a été transmis"

  Scénario: Le fournisseur de mon quotient familial est en panne
    Sachant que j'ai un compte sur FranceConnect
    Et que le fournisseur de mon quotient familial est en panne
    Quand je clique sur "S'identifier avec FranceConnect"
    Alors la page contient "Une erreur inattendue est survenue lors de la collecte des données"
    Et la page contient "Un rapport d'erreur a été transmis"

  Scénario: API Particulier ne répond pas
    Sachant que j'ai un compte sur FranceConnect
    Et que API Particulier ne répond pas
    Quand je clique sur "S'identifier avec FranceConnect"
    Alors la page contient "La récupération de votre quotient familial via FranceConnect n'a pas fonctionné"
    Et la page contient "Le service qui détient votre quotient familial ne répond pas pour le moment."
    Et la page contient "Votre attestation CAF avec le Guide CAF : Télécharger une attestation depuis Mon Compte (PDF, 309 Ko)."
    Et la page contient "Votre attestation MSA sur le site de la MSA."
    Et la page contient "Un rapport d'erreur a été transmis"
