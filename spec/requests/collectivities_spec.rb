describe "Return address from a collectivité portal" do
  let(:shipment) { create(:shipment) }
  let(:collectivity) { shipment.collectivity }

  def confirmation_page_after_portal_entry(redirect_uri)
    get "/collectivites/#{collectivity.siret}/me_connecter", params: {redirect_uri: redirect_uri}
    get "/collectivites/#{collectivity.siret}/confirmation/#{shipment.reference}"
    response.body
  end

  it "keeps the button towards an https portal" do
    expect(confirmation_page_after_portal_entry("https://site.example")).to include('href="https://site.example"', "Retourner sur le site de ma collectivité")
  end

  it "keeps the button towards an http portal" do
    expect(confirmation_page_after_portal_entry("http://site.example")).to include('href="http://site.example"', "Retourner sur le site de ma collectivité")
  end

  it "drops a javascript return address and its button" do
    expect(confirmation_page_after_portal_entry("javascript:alert(1)")).not_to include("javascript:", "Retourner sur le site de ma collectivité")
  end

  it "drops a return address that is not a URL and its button" do
    expect(confirmation_page_after_portal_entry("http://exa mple.com")).not_to include("exa mple", "Retourner sur le site de ma collectivité")
  end
end

describe "QR code downloaded from a collectivité page" do
  let(:collectivity) { create(:collectivity) }
  let(:download_link) { response.parsed_body.at_css("a[download]") }
  let(:image) { ChunkyPNG::Image.from_blob(Base64.decode64(download_link["href"].delete_prefix("data:image/png;base64,"))) }

  before { get "/collectivites/#{collectivity.siret}" }

  it "is announced and named as the 480 x 480 PNG it is" do
    expect(download_link["download"]).to eq("QRCode_#{collectivity.siret}.png")
    expect(response.body).to include("PNG – 480 x 480px")
    expect([image.width, image.height]).to eq([480, 480])
  end

  def dark?(x, y) = ChunkyPNG::Color.r(image[x, y]) < 128

  it "keeps a white quiet zone of 4 modules on its four sides, as the QR code norm asks" do
    dark_columns = image.width.times.select { |x| image.height.times.any? { |y| dark?(x, y) } }
    dark_rows = image.height.times.select { |y| image.width.times.any? { |x| dark?(x, y) } }
    finder_pattern_width = dark_columns.first.upto(image.width - 1).take_while { |x| dark?(x, dark_rows.first) }.size
    module_size = finder_pattern_width / 7
    margins = [dark_columns.first, dark_rows.first, image.width - 1 - dark_columns.last, image.height - 1 - dark_rows.last]

    expect(margins).to all(be >= 4 * module_size)
  end
end
