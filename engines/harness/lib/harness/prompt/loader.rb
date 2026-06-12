module Harness
  module Prompt
    # Discovers code-first prompts under Harness.config.prompt_paths.
    #
    # Layout:
    #   app/prompts/<category>/<slug>/v<n>.md.erb
    #   app/prompts/<category>/<slug>/v<n>.yml
    #
    # A `<category>.<slug>` slug resolves to the highest-versioned file
    # in that directory.
    class Loader
      class << self
        def discover!
          registry.clear
          Harness.config.prompt_paths.each do |root|
            discover_in(Pathname.new(root), registry)
          end
          registry
        end

        def registry
          @registry ||= {}
        end

        def reload!
          @registry = nil
          discover!
        end

        def lookup(slug)
          registry[slug.to_s]
        end

        def known_slugs
          registry.keys
        end

        private

        def discover_in(root, registry)
          return unless root.exist?
          # Layout: <root>/<category>/<slug>/v<n>.<ext>
          # Find all v<n> files at depth 3.
          root.glob("*/*/v*").each do |entry|
            next unless entry.file?
            slug_dir = entry.parent
            category = slug_dir.parent.basename.to_s
            slug_name = slug_dir.basename.to_s
            slug = "#{category}.#{slug_name}"

            ext = entry.extname
            if entry.basename.to_s.end_with?(".md.erb")
              format = "text"
            elsif ext == ".erb" || ext == ".md"
              format = "text"
            elsif ext == ".yml" || ext == ".yaml"
              format = "structured"
            else
              next
            end

            version = version_of(entry.basename.to_s)
            # If we already have a higher version for this slug, skip.
            if registry[slug] && registry[slug][:version] >= version
              next
            end

            registry[slug] = {
              slug: slug,
              path: entry.to_s,
              version: version,
              format: format,
              body: entry.read
            }
          end
        end

        def version_of(basename)
          # basename is "v1.md.erb" or "v2.yml"
          base = basename.split(".").first
          base[1..].to_i # strip the "v"
        end
      end
    end
  end
end
