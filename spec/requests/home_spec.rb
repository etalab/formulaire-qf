RSpec.describe "Information pages", type: :request do
  mail_address = /[\w.+-]+@[\w-]+(?:\.[\w-]+)+/

  %w[/accessibilite /cgu_usagers /cgu_administrations].each do |path|
    it "opens the mail app from each address on #{path} in one tap" do
      get path

      body = response.parsed_body.at("body")
      plain_addresses = body.xpath(".//text()[not(ancestor::a)]").flat_map { |node| node.text.scan(mail_address) }
      address_links = body.css("a").select { |link| link.text.match?(mail_address) }

      expect(plain_addresses).to be_empty
      expect(address_links).not_to be_empty
      address_links.each { |link| expect(link["href"]).to eq("mailto:#{link.text[mail_address]}") }
    end

    it "shows each link of #{path} as written, with no HTML entity in its text or its title" do
      get path

      links = response.parsed_body.css("a")
      shown_texts = links.flat_map { |link| [link.text, link["title"]] }

      expect(shown_texts.grep(/&#?\w+;/)).to be_empty
    end
  end
end
