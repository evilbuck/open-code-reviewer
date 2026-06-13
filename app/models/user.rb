class User < ApplicationRecord
  has_many :repositories, dependent: :nullify

  validates :github_id, presence: true, uniqueness: true
  validates :github_login, presence: true

  # Active Record encryption (Phase 1, github-oauth-connect).
  #
  # `encrypts :github_access_token` is the conventional Rails 8 API, but in
  # Rails 8.1.3 the macro does not register the attribute_alias that routes
  # `github_access_token=` writes to the `encrypted_github_access_token`
  # column. We sidestep that by reading/writing the column directly and
  # encrypting in a before_save callback. The column itself is still
  # `encrypted_github_access_token`; the public API is `github_access_token`.
  before_save :encrypt_github_access_token_attr, if: :should_encrypt_access_token?
  before_save :encrypt_github_scope_attr,           if: :should_encrypt_scope?

  def github_access_token
    decrypt_github_access_token
  end

  def github_access_token=(plaintext)
    @pending_github_access_token = plaintext
  end

  def github_scope
    decrypt_github_scope
  end

  def github_scope=(plaintext)
    @pending_github_scope = plaintext
  end

  def display_name
    name.presence || "@#{github_login}"
  end

  private

  def should_encrypt_access_token?
    defined?(@pending_github_access_token)
  end

  def should_encrypt_scope?
    defined?(@pending_github_scope)
  end

  def encrypt_github_access_token_attr
    self.encrypted_github_access_token = encrypt_value(@pending_github_access_token)
    @pending_github_access_token = nil
  end

  def encrypt_github_scope_attr
    self.encrypted_github_scope = encrypt_value(@pending_github_scope)
    @pending_github_scope = nil
  end

  def decrypt_github_access_token
    decrypt_value(encrypted_github_access_token)
  end

  def decrypt_github_scope
    decrypt_value(encrypted_github_scope)
  end

  def encrypt_value(plaintext)
    return nil if plaintext.nil?

    ActiveRecord::Encryption.encryptor.encrypt(
      plaintext,
      key_provider: ActiveRecord::Encryption.key_provider,
      cipher_options: { deterministic: false }
    )
  end

  def decrypt_value(ciphertext)
    return nil if ciphertext.blank?

    ActiveRecord::Encryption.encryptor.decrypt(
      ciphertext,
      key_provider: ActiveRecord::Encryption.key_provider
    )
  rescue ActiveRecord::Encryption::Errors::Decryption
    nil
  end
end
