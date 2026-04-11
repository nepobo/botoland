# Service for chunking document text into smaller pieces for RAG
module Rag
  class DocumentChunker
    # Chunk text into overlapping segments
    # @param text [String] The text to chunk
    # @param chunk_size [Integer] Target size of each chunk in characters
    # @param chunk_overlap [Integer] Number of overlapping characters between chunks
    # @return [Array<String>] Array of text chunks
    def chunk(text:, chunk_size: 1000, chunk_overlap: 200)
      return [] if text.blank?

      chunks = []
      start_pos = 0
      text_length = text.length

      while start_pos < text_length
        # Determine end position for this chunk
        end_pos = [start_pos + chunk_size, text_length].min

        # Try to find a good breaking point (sentence or paragraph boundary)
        end_pos = find_break_point(text, end_pos) if end_pos < text_length

        # Extract chunk
        chunk_text = text[start_pos...end_pos].strip
        chunks << chunk_text if chunk_text.present?

        # Move to next chunk with overlap
        start_pos = end_pos - chunk_overlap
        start_pos = [start_pos, start_pos + 1].max # Ensure progress

        # Break if we've reached the end
        break if start_pos >= text_length
      end

      chunks
    end

    private

    # Find a good breaking point near the target position
    # Prioritizes: paragraph > sentence > word boundaries
    def find_break_point(text, target_pos)
      # Look ahead and behind for good break points
      search_range = 100

      # Try to find paragraph break (\n\n)
      paragraph_break = find_pattern(text, target_pos, /\n\n/, search_range)
      return paragraph_break if paragraph_break

      # Try to find sentence break (.!?)
      sentence_break = find_pattern(text, target_pos, /[.!?]\s/, search_range)
      return sentence_break + 1 if sentence_break

      # Try to find word boundary
      word_break = find_pattern(text, target_pos, /\s/, search_range)
      return word_break if word_break

      # Fallback to target position
      target_pos
    end

    # Find a pattern near the target position
    def find_pattern(text, target_pos, pattern, search_range)
      # Search forward first
      forward_search = text[target_pos, search_range]
      if forward_search && (match = forward_search.match(pattern))
        return target_pos + match.begin(0)
      end

      # Search backward
      backward_start = [target_pos - search_range, 0].max
      backward_search = text[backward_start, search_range]
      if backward_search && (match = backward_search.reverse.match(pattern))
        return target_pos - match.begin(0)
      end

      nil
    end
  end
end
