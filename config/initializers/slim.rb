require "slim"

module SlimTemplateHandler
  def self.call(template, source = nil)
    new.call(template, source)
  end

  def call(template, source = nil)
    compiled_source = source || template.source
    Slim::Engine.new.call(compiled_source)
  end
end

ActionView::Template.register_template_handler(:slim, SlimTemplateHandler)
