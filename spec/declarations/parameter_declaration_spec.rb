require 'spec_helper'

RSpec.describe Rubyzen::Declarations::ParameterDeclaration do
  describe '#name' do
    it 'returns the parameter name' do
      file = parse_ruby(<<~RUBY)
        class Foo
          def bar(name, age); end
        end
      RUBY

      params = file.classes.first.instance_methods.first.parameters
      expect(params.map(&:name)).to eq([:name, :age])
    end
  end

  describe '#keyword_rest?' do
    def parameters_of(signature)
      file = parse_ruby(<<~RUBY)
        class Foo
          def bar(#{signature}); end
          def baz; end
        end
      RUBY
      file.classes.first.instance_methods.first.parameters
    end

    it 'is true for a named ** parameter' do
      expect(parameters_of('a, **opts').map(&:keyword_rest?)).to eq([false, true])
    end

    it 'is true for an anonymous ** parameter' do
      expect(parameters_of('**').map(&:keyword_rest?)).to eq([true])
    end

    it 'is false for other parameter kinds' do
      params = parameters_of('a, b = 1, *args, c:, d: 1, &blk')
      expect(params.map(&:keyword_rest?)).to all(be(false))
    end
  end

  describe '#name for an anonymous keyword rest parameter' do
    it 'returns :**' do
      file = parse_ruby(<<~RUBY)
        class Foo
          def bar(**); end
          def baz; end
        end
      RUBY

      param = file.classes.first.instance_methods.first.parameters.first
      expect(param.name).to eq(:**)
    end
  end

  describe '#default_value' do
    it 'returns the default value when present' do
      file = parse_ruby(<<~RUBY)
        class Foo
          def bar(x = 42); end
        end
      RUBY

      param = file.classes.first.instance_methods.first.parameters.first
      expect(param.default_value).to eq(42)
    end

    it 'returns nil when no default value' do
      file = parse_ruby(<<~RUBY)
        class Foo
          def bar(x); end
        end
      RUBY

      param = file.classes.first.instance_methods.first.parameters.first
      expect(param.default_value).to be_nil
    end
  end

  describe '#class_name' do
    it 'returns the enclosing class name' do
      file = parse_ruby(<<~RUBY)
        class Calculator
          def compute(x); end
        end
      RUBY

      param = file.classes.first.instance_methods.first.parameters.first
      expect(param.class_name).to eq('Calculator')
    end
  end

  describe '#file_path' do
    it 'returns the file path' do
      file = parse_ruby(<<~RUBY, file_path: '/app/calc.rb')
        class Foo
          def bar(x); end
        end
      RUBY

      param = file.classes.first.instance_methods.first.parameters.first
      expect(param.file_path).to eq('/app/calc.rb')
    end
  end

  describe '#line' do
    it 'returns the line number' do
      file = parse_ruby(<<~RUBY)
        class Foo
          def bar(x); end
        end
      RUBY

      param = file.classes.first.instance_methods.first.parameters.first
      expect(param.line).to be_a(Integer)
    end
  end
end
