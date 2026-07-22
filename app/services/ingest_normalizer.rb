module IngestNormalizer
  ROLE_MAP = {
    'top' => 'top',
    'jng' => 'jungle',
    'jungle' => 'jungle',
    'mid' => 'mid',
    'bot' => 'bot',
    'bottom' => 'bot',
    'sup' => 'support',
    'support' => 'support'
  }.freeze

  def self.aliases
    @aliases ||= begin
      path = Rails.root.join('config', 'aliases.json')
      if File.exist?(path)
        JSON.parse(File.read(path))
      else
        {}
      end
    rescue => e
      Rails.logger.error "Failed to load aliases.json: #{e.message}"
      {}
    end
  end

  def self.resolve_alias(name)
    return '' if name.nil?
    cleaned = name.to_s.downcase.strip
    aliases[cleaned] || cleaned
  end

  def self.normalize_role(role_name)
    return nil if role_name.nil?
    ROLE_MAP[role_name.to_s.downcase.strip]
  end

  def self.normalize_patch(patch)
    return '' if patch.nil?
    trimmed = patch.to_s.strip
    if trimmed.start_with?('16.')
      trimmed.sub('16.', '26.')
    else
      trimmed
    end
  end
end
