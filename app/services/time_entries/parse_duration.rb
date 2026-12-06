module TimeEntries
  # Accepts "1h 30m", "90m", "1.5", "1.5h", "1:30" and returns whole minutes (nil when unreadable).
  class ParseDuration
    def self.call(text) = new(text).call

    def initialize(text) = @text = text.to_s.strip.downcase

    def call
      return nil if @text.blank?

      if (m = @text.match(/\A(\d{1,3}):([0-5]\d)\z/))
        m[1].to_i * 60 + m[2].to_i
      elsif (m = @text.match(/\A(?:(\d+(?:\.\d+)?)\s*h(?:ours?|rs?)?)?\s*(?:(\d+)\s*m(?:in(?:ute)?s?)?)?\z/)) && (m[1] || m[2])
        (m[1].to_f * 60).round + m[2].to_i
      elsif @text.match?(/\A\d+(\.\d+)?\z/)
        (@text.to_f * 60).round
      end
    end
  end
end
