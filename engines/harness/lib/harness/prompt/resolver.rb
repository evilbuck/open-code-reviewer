module Harness
  module Prompt
    # Resolves a slug to a usable prompt body. Lookup order:
    #   1. harness_prompt_versions row (unexpired) for slug+version, or the
    #      latest unexpired row for the slug.
    #   2. Code prompt at app/prompts/.../v<n>.<ext>
    #   3. Raises Harness::PromptNotFound.
    class Resolver
      Result = Struct.new(:slug, :version, :body, :format, :source, keyword_init: true) do
        def to_h
          { slug: slug, version: version, body: body, format: format, source: source }
        end
      end

      class << self
        # Resolve by slug. Optionally target a specific version; otherwise
        # pick the latest unexpired DB override, else the highest code version.
        def resolve(slug, version: nil)
          slug = slug.to_s
          # 1. DB override
          scope = Harness::PromptVersion.where(slug: slug).where("expires_at IS NULL OR expires_at > ?", Time.current)
          scope = scope.where(version: version) if version
          db_row = scope.order(version: :desc).first
          return Result.new(slug: slug, version: db_row.version, body: db_row.body, format: db_row.format, source: :db) if db_row

          # 2. Code
          code = Loader.lookup(slug)
          return Result.new(slug: slug, version: code[:version], body: code[:body], format: code[:format], source: :code) if code

          raise PromptNotFound, slug
        end

        def exists?(slug)
          resolve(slug)
          true
        rescue PromptNotFound
          false
        end
      end
    end
  end
end
