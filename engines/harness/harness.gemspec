$LOAD_PATH.push File.expand_path("lib", __dir__)

require "harness/version"

Gem::Specification.new do |spec|
  spec.name        = "harness"
  spec.version     = Harness::VERSION
  spec.authors     = ["Opencode Reviewer Team"]
  spec.summary     = "A Rails-mountable engine that wraps Ruby LLM and provides prompt + workflow management."
  spec.description = "Harness is a Rails engine that gives a small team a single, governed surface to define, version, override, and execute LLM prompts and workflows across multiple providers."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.2"

  spec.files = Dir[
    "{app,config,db,lib}/**/*",
    "MIT-LICENSE",
    "Rakefile",
    "README.md"
  ]

  spec.add_dependency "rails", ">= 8.0"
  spec.add_dependency "ruby_llm", ">= 1.0"
end
