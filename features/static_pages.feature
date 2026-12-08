# language: fr

Fonctionnalité: Consulter les pages statiques
  Contexte:
    Quand je me rends sur la page d'accueil

  Scénario: Je me rends sur la FAQ
    Et que je clique sur "Aide et FAQ"
    Alors la page contient "Aide et Foire aux questions du formulaire national de transmission du quotient familial"
    Et le titre de l'onglet contient "Aide et Foire aux questions"

  Scénario: Je me rends sur la déclaration d'accessibilité
    Et que je clique sur "Accessibilité : partiellement conforme"
    Alors le titre de l'onglet contient "Déclaration d’accessibilité"
    Et la page contient "partiellement conforme"
    Et la page ne contient pas "totalement conforme"

  Scénario: Je me rends sur les CGU usagers
    Et que je clique sur "Conditions Générales d'Utilisation - Usagers"
    Alors la page contient "Conditions Générales d'Utilisation du formulaire national de transmission du quotient familial (QF) - à destination des usagers"

  Scénario: Je me rends sur les CGU administrations
    Et que je clique sur "Conditions Générales d'Utilisation - Administrations"
    Alors la page contient "Conditions Générales d'Utilisation du formulaire national de transmission du quotient familial (QF) - à destination des administrations"

  Scénario: Je me rends sur les statistiques
    Et que je clique sur "Statistiques"
    Alors la page contient "Statistiques du formulaire national de transmission du quotient familial"
