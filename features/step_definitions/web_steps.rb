Quand("print the page") do
  log page.body
end

Quand("je me rends sur la page d'accueil") do
  visit "/"
end

Quand("je recharge la page") do
  visit current_url
end

Quand("je me rends sur la page d'erreur d'authentification avec un CSRF detecté") do
  visit "/auth/failure?message=csrf_detected&strategy=france_connect"
end

Sachantque("j'arrive sur le formulaire depuis le portail de ma collectivité") do
  visit "/collectivites/21040107100019/me_connecter?external_id=DOSSIER-MAJASTRES&redirect_uri=https://parents.logiciel-enfance.fr/majastres"
end

Sachantque("j'arrive sur le formulaire depuis le portail de ma collectivité avec l'adresse de retour {string}") do |redirect_uri|
  visit "/collectivites/21040107100019/me_connecter?#{{external_id: "DOSSIER-MAJASTRES", redirect_uri: redirect_uri}.to_query}"
end

Sachantque("j'arrive sur le formulaire depuis le portail de ma collectivité sans dossier ni lien de retour") do
  visit "/collectivites/21040107100019/me_connecter?external_id=&redirect_uri="
end

Sachantque("j'arrive sur le formulaire depuis le portail de Verifville") do
  visit "/collectivites/21130055300016/me_connecter?external_id=DOSSIER-VERIFVILLE&redirect_uri=https://app.monespacefamille.fr/verifville"
end

Alors("la page contient {string}") do |content|
  expect(page).to have_content(content)
end

Alors("la page ne contient pas {string}") do |content|
  expect(page).to have_no_content(content)
end

Alors("le texte {string} précède le bouton {string}") do |text, button|
  expect(page).to have_xpath(XPath.descendant[XPath.string.n.equals(text)].axis(:following, :button)[XPath.string.n.equals(button)])
end

Alors("le lien {string} mène à {string}") do |label, href|
  expect(page).to have_link(href: href, exact_text: label)
end

Quand(/je clique sur (le (?:dernier|premier) )?"([^"]+)"\s*$/) do |position, label|
  case position
  when "le dernier "
    page.all("a", text: label).last.click
  when "le premier "
    page.all("a", text: label).first.click
  else
    click_link_or_button label
  end
end

Quand("je remplis {string} avec {string}") do |label, value|
  fill_in label, with: value
end

Quand("je cherche {string}") do |query|
  fill_in "Nom ou code postal de votre commune", with: query
  click_button "Rechercher"
end

Alors("le titre de l'onglet contient {string}") do |title|
  expect(page).to have_title(title, exact: false)
end

# rubocop:disable Lint/Debugger
Alors("debug") do
  debugger
end
# rubocop:enable Lint/Debugger

Alors("la page contient la référence de ma demande") do
  expect(page).to have_content(Shipment.last.reference)
end

Alors("le navigateur ne garde pas la page en cache") do
  expect(page.response_headers["Cache-Control"]).to include("no-store")
end

Alors("FranceConnect a terminé ma session") do
  expect(FranceConnectLogoutCallbacks.paths).not_to be_empty
end

Alors("FranceConnect a terminé ma session une seule fois") do
  expect(FranceConnectLogoutCallbacks.paths.size).to eq(1)
end
