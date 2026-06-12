module Harness
  class PromptVersionsController < ApplicationController
    def index
      @code_prompts = Harness::Prompt::Loader.registry.values.sort_by { |p| p[:slug] }
      @db_overrides = Harness::PromptVersion.order(slug: :asc, version: :desc).limit(200)
    end

    def edit
      @slug = params[:slug]
      @existing_versions = Harness::PromptVersion.where(slug: @slug).order(version: :desc)
      @new_version = (@existing_versions.maximum(:version) || 0) + 1
    end

    def update
      slug = params[:slug]
      new_version = Harness::PromptVersion.where(slug: slug).maximum(:version).to_i + 1
      pv = Harness::PromptVersion.new(
        slug: slug,
        version: new_version,
        body: params.require(:body),
        format: params[:format].presence || "text",
        notes: params[:notes].presence,
        expires_at: parse_expires_at(params[:expires_at])
      )
      if pv.save
        redirect_to harness.prompt_versions_path, notice: "Created #{slug}@v#{new_version}"
      else
        flash.now[:alert] = pv.errors.full_messages.to_sentence
        @slug = slug
        @existing_versions = Harness::PromptVersion.where(slug: slug).order(version: :desc)
        @new_version = new_version
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def parse_expires_at(value)
      return nil if value.blank?
      Time.zone.parse(value)
    rescue ArgumentError
      nil
    end
  end
end
