module ApplicationHelper
  def external_link(text, url)
    link_to text, url, target: "_blank", rel: "noopener noreferrer", title: "#{text} - nouvelle fenêtre"
  end

  def long_date(date)
    day = (date.day == 1) ? "1er" : date.day
    "#{day}\u00A0#{l(date, format: :month_year)}"
  end
end
