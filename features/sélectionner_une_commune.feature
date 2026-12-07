# language: fr

Fonctionnalité: Trouver sa collectivité par sa commune
  Contexte:
    Etant donné l'existence de la collectivité de Majastres
    Et l'existence de la collectivité de Saint-Paul-sur-Ubaye
    Et l'existence de la commune de Bohars et de Brest Métropole
    Et l'existence de la CA du Libournais, qui sert Libourne, Pomerol et Saint-Médard-de-Guizières
    Et l'existence de la CC du Pays d'Iroise, qui sert Le Conquet
    Et l'existence du syndicat scolaire de Bocquegney, sans commune connue
    Et l'existence de la collectivité inactive de Sainville
    Quand je me rends sur la page d'accueil
    Et que je clique sur le premier "Débuter la démarche"

  Scénario: J'arrive sur la recherche vide
    Alors la page contient "Je trouve la collectivité à laquelle seront transmises mes données"
    Et la page contient "Nom ou code postal de votre commune"
    Et la page contient "Le service n'est pas encore proposé dans toutes les communes."
    Et la page contient "Durée restante"

  Scénario: Je trouve ma commune par son nom et je m'identifie
    Quand je cherche "majastres"
    Alors la page contient "1 résultat pour « majastres »"
    Et le titre de l'onglet contient "1 résultat pour « majastres »"
    Et la page contient "Majastres (04270) →, données transmises à Majastres"
    Et la page ne contient pas "Plusieurs collectivités proposent ce service"
    Quand je clique sur "Majastres"
    Alors la page contient "S'identifier avec FranceConnect"
    Et la page contient "Majastres (04)"

  Scénario: Le titre de l'onglet nomme la collectivité de la page, dès la première visite
    Quand je cherche "majastres"
    Et que je clique sur "Majastres"
    Alors le titre de l'onglet contient "Transmettre mon quotient familial à Majastres via FranceConnect"
    Quand je me rend sur la page de "COMMUNE DE SAINT PAUL SUR UBAYE"
    Alors le titre de l'onglet contient "Transmettre mon quotient familial à COMMUNE DE SAINT PAUL SUR UBAYE via FranceConnect"

  Scénario: Je trouve ma commune par son code postal
    Quand je cherche "04270"
    Alors la page contient "1 résultat pour « 04270 »"
    Et la page contient "Majastres (04270) →, données transmises à Majastres"

  Scénario: Mon code postal couvre deux communes d'une même communauté, sans aide au choix
    Quand je cherche "33500"
    Alors la page contient "2 résultats pour « 33500 »"
    Et la page contient "Libourne (33500) →, données transmises à CA DU LIBOURNAIS"
    Et la page contient "Pomerol (33500) →, données transmises à CA DU LIBOURNAIS"
    Et la page ne contient pas "Plusieurs collectivités proposent ce service"

  Scénario: Je trouve ma commune par son code postal écrit avec une espace
    Quand je cherche "33 500"
    Alors la page contient "2 résultats pour « 33 500 »"
    Et la page contient "Libourne (33500) →, données transmises à CA DU LIBOURNAIS"

  Scénario: Je trouve ma commune par un mot de son nom autre que le premier
    Quand je cherche "conquet"
    Alors la page contient "1 résultat pour « conquet »"
    Et la page contient "Le Conquet (29217) →, données transmises à CC DU PAYS D'IROISE"

  Scénario: Je trouve ma commune en écrivant « St. » pour « Saint »
    Quand je cherche "St. Médard"
    Alors la page contient "1 résultat pour « St. Médard »"
    Et la page contient "Saint-Médard-de-Guizières (33230) →, données transmises à CA DU LIBOURNAIS"

  Scénario: Le nom d'une collectivité ne répond pas à un morceau pris au milieu d'un mot
    Quand je cherche "ournais"
    Alors la page contient "Aucun résultat pour « ournais »"

  Scénario: Je trouve ma commune en écrivant « St » pour « Saint », sans tiret ni majuscule
    Quand je cherche "st paul sur ubaye"
    Alors la page contient "1 résultat pour « st paul sur ubaye »"
    Et la page contient "Saint-Paul-sur-Ubaye (04530) →, données transmises à COMMUNE DE SAINT PAUL SUR UBAYE"

  Scénario: Je trouve la communauté dont ma commune est membre
    Quand je cherche "Guipavas"
    Alors la page contient "1 résultat pour « Guipavas »"
    Et la page contient "Guipavas (29490) →, données transmises à BREST METROPOLE"

  Scénario: Ma commune est servie par deux collectivités, je choisis
    Quand je cherche "Bohars"
    Alors la page contient "2 résultats pour « Bohars »"
    Et le titre de l'onglet contient "2 résultats pour « Bohars »"
    Et la page contient "Plusieurs collectivités proposent ce service à Bohars. Choisissez celle qui vous demande votre quotient familial."
    Et la page contient "Bohars (29820) →, données transmises à COMMUNE DE BOHARS"
    Et la page contient "Bohars (29820) →, données transmises à BREST METROPOLE"
    Quand je clique sur "BREST METROPOLE"
    Alors la page contient "BREST METROPOLE (29)"

  Scénario: Je trouve une collectivité par son nom
    Quand je cherche "Bocquegney"
    Alors la page contient "1 résultat pour « Bocquegney »"
    Quand je clique sur "SYNDICAT SCOLAIRE DE BOCQUEGNEY-GORHEY-HENNECOURT"
    Alors la page contient "S'identifier avec FranceConnect"

  Scénario: Je trouve une collectivité par son nom écrit sans ses tirets
    Quand je cherche "Gorhey Hennecourt"
    Alors la page contient "1 résultat pour « Gorhey Hennecourt »"
    Et la page contient "SYNDICAT SCOLAIRE DE BOCQUEGNEY-GORHEY-HENNECOURT"

  Scénario: Je trouve une communauté par son nom, une seule fois
    Quand je cherche "Libournais"
    Alors la page contient "1 résultat pour « Libournais »"
    Et la page contient "Libourne (33500) →, données transmises à CA DU LIBOURNAIS"

  Scénario: Une recherche faite seulement de ponctuation montre la recherche vide
    Quand je cherche "--"
    Alors la page contient "Le service n'est pas encore proposé dans toutes les communes."
    Et la page ne contient pas "résultat"

  Scénario: Ma commune n'est servie par aucune collectivité
    Quand je cherche "Quimper"
    Alors la page contient "Aucun résultat pour « Quimper »"
    Et le titre de l'onglet contient "Aucun résultat pour « Quimper »"
    Et la page contient "Ce service n'est pas encore proposé dans cette commune."
    Et la page contient "Comment transmettre votre quotient familial ?"
    Et la page ne contient pas "Durée restante"

  Scénario: Une collectivité inactive n'est pas proposée
    Quand je cherche "Sainville"
    Alors la page contient "Aucun résultat pour « Sainville »"

  Scénario: Une recherche d'un seul caractère montre la recherche vide
    Quand je cherche "b"
    Alors la page contient "Le service n'est pas encore proposé dans toutes les communes."
    Et la page ne contient pas "résultat"

  Scénario: Déjà identifié avec FranceConnect, je choisis de nouveau la collectivité et dois m'identifier encore
    Sachant que j'ai un compte sur FranceConnect
    Et que j'ai un quotient familial CAF sans enfants via France Connect
    Et que je cherche "Majastres"
    Et que je clique sur "Majastres"
    Et que je clique sur "S'identifier avec FranceConnect"
    Et que la page contient "Je relis et transmets mes données à Majastres (04)"
    Quand je me rends sur la page d'accueil
    Et que je clique sur le premier "Débuter la démarche"
    Et que je cherche "Majastres"
    Et que je clique sur "Majastres"
    Alors la page contient "S'identifier avec FranceConnect"
    Et la page ne contient pas "Je relis et transmets mes données"

  Scénario: Je ne peux pas consulter la page d'une collectivité inactive
    Quand je me rend sur la page de "Sainville"
    Alors la page ne contient pas "Sainville"
    Et la page contient "Collectivité non trouvée"
    Et la page ne contient pas "Un rapport d'erreur a été transmis"
