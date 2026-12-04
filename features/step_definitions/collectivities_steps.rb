def create_collectivity_serving(communes, **attributes)
  collectivity = Collectivity.find_by(siret: attributes[:siret]) || FactoryBot.create(:collectivity, **attributes)
  communes.each do |name, code_cog, postal_code|
    collectivity.served_communes.exists?(code_cog:) ||
      FactoryBot.create(:served_commune, collectivity:, name:, code_cog:, postal_codes: [postal_code])
  end
  collectivity
end

Soit("l'existence de la collectivité de Majastres") do
  create_collectivity_serving([["Majastres", "04107", "04270"]], name: "Majastres", siret: "21040107100019", code_cog: "04107", status: :active, departement: "04")
end

Soit("l'existence de la collectivité de Saint-Paul-sur-Ubaye") do
  create_collectivity_serving([["Saint-Paul-sur-Ubaye", "04193", "04530"]], name: "COMMUNE DE SAINT PAUL SUR UBAYE", siret: "21040193000016", code_cog: "04193", status: :active, departement: "04")
end

Soit("l'existence de la commune de Bohars et de Brest Métropole") do
  create_collectivity_serving([["Bohars", "29011", "29820"]], name: "COMMUNE DE BOHARS", siret: "21290011200013", code_cog: "29011", status: :active, departement: "29")
  create_collectivity_serving([["Brest", "29019", "29200"], ["Bohars", "29011", "29820"], ["Guipavas", "29075", "29490"]], name: "BREST METROPOLE", siret: "24290031400012", code_cog: "29019", status: :active, departement: "29")
end

Soit("l'existence de la CA du Libournais, qui sert Libourne, Pomerol et Saint-Médard-de-Guizières") do
  create_collectivity_serving([["Libourne", "33243", "33500"], ["Pomerol", "33328", "33500"], ["Saint-Médard-de-Guizières", "33447", "33230"]], name: "CA DU LIBOURNAIS", siret: "20007009200016", code_cog: "33243", status: :active, departement: "33")
end

Soit("l'existence de la CC du Pays d'Iroise, qui sert Le Conquet") do
  create_collectivity_serving([["Le Conquet", "29040", "29217"]], name: "CC DU PAYS D'IROISE", siret: "24290007400004", code_cog: "29119", status: :active, departement: "29")
end

Soit("l'existence du syndicat scolaire de Bocquegney, sans commune connue") do
  create_collectivity_serving([], name: "SYNDICAT SCOLAIRE DE BOCQUEGNEY-GORHEY-HENNECOURT", siret: "25880123400018", code_cog: "88063", status: :active, departement: "88")
end

Soit("l'existence de la collectivité de Barcelonnette") do
  Collectivity.find_by(siret: "21040019900001") ||
    FactoryBot.create(:collectivity, name: "Barcelonnette", siret: "21040019900001", code_cog: "04019", status: :active, departement: "04")
end

Soit("l'existence de la collectivité de Verifville") do
  Collectivity.find_by(siret: "21130055300016") ||
    FactoryBot.create(:collectivity, name: "Verifville", siret: "21130055300016", code_cog: "13055", status: :active, departement: "13")
end

Soit("l'existence de la collectivité inactive de Sainville") do
  create_collectivity_serving([["Sainville", "28363", "28700"]], name: "Sainville", siret: "21280363900013", code_cog: "28363", status: :inactive, departement: "28")
end

Quand("je me rend sur la page de {string}") do |name|
  collectivity = Collectivity.find_by!(name: name)
  visit collectivity_path(collectivity.siret)
end

Quand("je me rends sur la page de transmission de {string}") do |name|
  collectivity = Collectivity.find_by!(name: name)
  visit collectivity_new_shipment_path(collectivity.siret)
end

Quand("j'envoie le formulaire de transmission de {string}") do |name|
  collectivity = Collectivity.find_by!(name: name)
  page.driver.submit :post, collectivity_shipments_path(collectivity.siret), {}
end

Alors("la collectivité a reçu un seul envoi") do
  expect(Shipment.count).to eq(1)
end

Quand("je garde la page de transmission ouverte dans un autre onglet") do
  form = find("form[action$='/shipments']")
  @other_tab_form = {action: form["action"], authenticity_token: form.find("input[name='authenticity_token']", visible: false).value}
end

Quand("je transmets les données depuis l'autre onglet") do
  page.driver.submit :post, @other_tab_form[:action], {authenticity_token: @other_tab_form[:authenticity_token]}
end
