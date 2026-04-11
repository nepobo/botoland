# Service for extracting text content from various file types
module Rag
  class TextExtractor
    MAX_FILE_SIZE = 5.megabytes

    class FileTooLargeError < StandardError; end
    class UnsupportedFileTypeError < StandardError; end
    class ExtractionError < StandardError; end

    # Extract text from an uploaded file
    # @param file [ActionDispatch::Http::UploadedFile, File, Tempfile] The uploaded file
    # @return [Hash] Hash with :content (String) and :metadata (Hash)
    def extract(file)
      # Validate that we have a file-like object
      unless file.respond_to?(:read)
        raise ExtractionError, "Expected a file object, got #{file.class.name}. Ensure the form has multipart: true"
      end

      validate_file_size!(file)

      content_type = detect_content_type(file)
      text = case content_type
             when :txt
               extract_from_txt(file)
             when :pdf
               extract_from_pdf(file)
             when :docx
               extract_from_docx(file)
             when :html
               extract_from_html(file)
             when :markdown
               extract_from_markdown(file)
             else
               raise UnsupportedFileTypeError, "Unsupported file type. Supported: TXT, PDF, DOCX, HTML, MD"
             end

      validate_content_size!(text)

      {
        content: text,
        metadata: {
          original_size: file.size,
          content_type: content_type,
          extracted_at: Time.current
        }
      }
    rescue StandardError => e
      raise ExtractionError, "Failed to extract text: #{e.message}"
    end

    private

    def validate_file_size!(file)
      return unless file.size > MAX_FILE_SIZE

      raise FileTooLargeError, "File size (#{file.size} bytes) exceeds maximum allowed size (#{MAX_FILE_SIZE} bytes)"
    end

    def validate_content_size!(text)
      return unless text.bytesize > MAX_FILE_SIZE

      raise FileTooLargeError,
            "Extracted content size (#{text.bytesize} bytes) exceeds maximum allowed size (#{MAX_FILE_SIZE} bytes)"
    end

    def detect_content_type(file)
      filename = if file.respond_to?(:original_filename)
                   file.original_filename
                 elsif file.respond_to?(:path)
                   file.path
                 else
                   raise ExtractionError, "Cannot determine filename from #{file.class.name}"
                 end

      extension = File.extname(filename.to_s).downcase

      case extension
      when ".txt"
        :txt
      when ".pdf"
        :pdf
      when ".docx"
        :docx
      when ".html", ".htm"
        :html
      when ".md", ".markdown"
        :markdown
      else
        :unknown
      end
    end

    def extract_from_txt(file)
      file.rewind if file.respond_to?(:rewind)
      content = file.read

      # Detect encoding and convert to UTF-8 if needed
      if content.encoding != Encoding::UTF_8
        content = content.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
      end

      content.strip
    end

    def extract_from_pdf(file)
      require "pdf-reader"

      file.rewind if file.respond_to?(:rewind)
      reader = PDF::Reader.new(file)

      text = reader.pages.map(&:text).join("\n\n")
      text.strip
    rescue LoadError
      raise UnsupportedFileTypeError,
            "PDF support requires 'pdf-reader' gem. Add to Gemfile: gem 'pdf-reader'"
    rescue PDF::Reader::MalformedPDFError => e
      raise ExtractionError, "Malformed PDF file: #{e.message}"
    rescue StandardError => e
      raise ExtractionError, "PDF extraction failed: #{e.message}"
    end

    def extract_from_docx(file)
      require "docx"

      file.rewind if file.respond_to?(:rewind)

      # Docx gem requires a file path, so we need to write to temp file if it's an upload
      if file.is_a?(ActionDispatch::Http::UploadedFile)
        temp_file = Tempfile.new(["document", ".docx"])
        temp_file.binmode
        temp_file.write(file.read)
        temp_file.close

        doc = Docx::Document.open(temp_file.path)
        text = doc.paragraphs.map(&:text).join("\n\n")

        temp_file.unlink
      else
        doc = Docx::Document.open(file.path)
        text = doc.paragraphs.map(&:text).join("\n\n")
      end

      text.strip
    rescue LoadError
      raise UnsupportedFileTypeError,
            "DOCX support requires 'docx' gem. Add to Gemfile: gem 'docx'"
    rescue StandardError => e
      raise ExtractionError, "DOCX extraction failed: #{e.message}"
    end

    def extract_from_html(file)
      require "nokogiri"

      file.rewind if file.respond_to?(:rewind)
      content = file.read

      # Parse HTML and extract text
      doc = Nokogiri::HTML(content)

      # Remove script and style tags
      doc.css("script, style").each(&:remove)

      # Get cleaned text
      text = doc.text
                .gsub(/\s+/, " ")
                .strip

      text = text.encode("UTF-8", invalid: :replace, undef: :replace, replace: "") if text.encoding != Encoding::UTF_8

      text
    rescue LoadError
      # Fallback to basic stripping if nokogiri not available
      file.rewind if file.respond_to?(:rewind)
      content = file.read

      # Basic HTML stripping
      text = content.gsub(/<[^>]+>/, " ")
                    .gsub(/\s+/, " ")
                    .strip

      text = text.encode("UTF-8", invalid: :replace, undef: :replace, replace: "") if text.encoding != Encoding::UTF_8

      text
    end

    def extract_from_markdown(file)
      file.rewind if file.respond_to?(:rewind)
      content = file.read

      # Keep markdown as is - it's already quite readable
      if content.encoding != Encoding::UTF_8
        content = content.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
      end

      content.strip
    end
  end
end
