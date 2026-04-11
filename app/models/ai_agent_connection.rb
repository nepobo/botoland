class AiAgentConnection < ApplicationRecord
  enum :last_test_status, { never_tested: 0, test_passed: 1, test_failed: 2 }

  scope :active, -> { where(active: true) }

  validates :provider_key, :name, presence: true
  validates :provider_key, uniqueness: true
  validate :provider_supported

  before_validation :normalize_provider_key
  before_validation :assign_name, on: :create

  def provider_label
    AiProviders::ProviderFactory.display_name(provider_key)
  end

  def credential_namespace
    AiProviders::ProviderFactory.credential_namespace(provider_key)
  end

  def credentials_configured?
    AiProviders::ProviderFactory.credentials_configured?(provider_key)
  end

  def missing_credential_keys
    AiProviders::ProviderFactory.missing_credential_keys(provider_key)
  end

  def credentials_example_yaml
    AiProviders::ProviderFactory.credential_example_yaml(provider_key)
  end

  def connection_options
    (settings || {}).deep_symbolize_keys
  end

  def usable?
    active? && !blocked? && credentials_configured?
  end

  class << self
    def sync_supported!
      AiProviders::ProviderFactory.supported_providers.each do |provider_key|
        connection = find_or_initialize_by(provider_key: provider_key)
        connection.name = AiProviders::ProviderFactory.display_name(provider_key) if connection.name.blank?
        if connection.default_model.blank?
          connection.default_model = AiProviders::ProviderFactory.default_model(provider_key)
        end
        connection.active = true if connection.new_record?
        connection.blocked = false if connection.new_record?
        connection.save! if connection.new_record? || connection.changed?
      end
    end

    def selectable_provider_options
      connections_by_key = all.index_by(&:provider_key)

      AiProviders::ProviderFactory.supported_providers.each_with_object([]) do |provider_key, options|
        next unless AiProviders::ProviderFactory.credentials_configured?(provider_key)

        connection = connections_by_key[provider_key]
        next if connection&.active? == false || connection&.blocked?

        options << [AiProviders::ProviderFactory.display_name(provider_key), provider_key]
      end
    end

    def unavailable_provider_infos
      connections_by_key = all.index_by(&:provider_key)

      AiProviders::ProviderFactory.supported_providers.filter_map do |provider_key|
        connection = connections_by_key[provider_key]
        missing_keys = AiProviders::ProviderFactory.missing_credential_keys(provider_key)

        next if missing_keys.empty? && connection&.active? != false && !connection&.blocked?

        {
          provider_key: provider_key,
          provider_label: AiProviders::ProviderFactory.display_name(provider_key),
          missing_keys: missing_keys,
          blocked: connection&.blocked? || false,
          inactive: connection&.active? == false,
          credential_namespace: AiProviders::ProviderFactory.credential_namespace(provider_key)
        }
      end
    end

    def available_new_provider_options
      existing_keys = pluck(:provider_key)
      AiProviders::ProviderFactory.provider_options.reject { |_name, key| existing_keys.include?(key) }
    end
  end

  private

  def normalize_provider_key
    self.provider_key = provider_key.to_s.downcase.presence
  end

  def assign_name
    self.name = provider_label if name.blank? && provider_key.present?
  end

  def provider_supported
    return if provider_key.blank? || AiProviders::ProviderFactory.supported?(provider_key)

    errors.add(:provider_key, "is not supported")
  end
end
