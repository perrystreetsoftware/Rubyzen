require 'rubyzen/rspec'
require_relative 'support/parse_helper'
require_relative 'support/skills_helper'

RSpec.configure do |config|
  config.formatter = :documentation
end
