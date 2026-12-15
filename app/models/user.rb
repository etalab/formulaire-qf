class User
  attr_reader :sub, :first_names, :last_name

  def initialize(sub: nil, first_names: nil, last_name: nil)
    @sub = sub
    @first_names = first_names
    @last_name = last_name
  end

  def authenticated?
    sub.present?
  end

  def display_name
    "#{@first_names} #{@last_name}"
  end
end
