# -*- coding: utf-8 -*-
#
# A small replacement for the iconv extension, which was removed from
# Ruby.  It implements the subset of the API used by qwikWeb and by the
# HTree library: Iconv.new/iconv/close and Iconv.conv, together with the
# exception classes.
#
# qwikWeb keeps the logical character set of a String in its @charset
# attribute.  The conversion methods take the real encodings as
# arguments, decode accordingly, and tag the result with the destination
# encoding so that later String operations behave sensibly.
#
# Conversion errors carry the successfully converted part and the part
# which could not be converted, so callers can recover character by
# character.

class Iconv
  class Failure < StandardError
    attr_reader :success, :failed

    def initialize(success, failed, message = nil)
      @success = success.to_s.dup.force_encoding(Encoding::ASCII_8BIT)
      @failed  = failed.to_s.dup.force_encoding(Encoding::ASCII_8BIT)
      super(message || 'iconv conversion failed')
    end
  end

  class IllegalSequence < Failure
    def initialize(success, failed)
      super(success, failed, 'illegal sequence')
    end
  end

  class InvalidCharacter < Failure
    def initialize(success, failed)
      super(success, failed, 'invalid character')
    end
  end

  # Characters whose mapping differs between the strict JIS X 0208 and
  # Microsoft's CP932/Windows-31J variant.  qwikWeb's pages are CP932
  # data, but its historical iconv behaviour used the strict JIS mapping
  # for these code points.
  WINDOWS_TO_STRICT = {
    "\uFF5E" => "\u301C",	# FULLWIDTH TILDE -> WAVE DASH
    "\u2225" => "\u2016",	# PARALLEL TO -> DOUBLE VERTICAL LINE
    "\uFF0D" => "\u2212",	# FULLWIDTH HYPHEN-MINUS -> MINUS SIGN
    "\uFFE0" => "\u00A2",	# FULLWIDTH CENT SIGN -> CENT SIGN
    "\uFFE1" => "\u00A3",	# FULLWIDTH POUND SIGN -> POUND SIGN
    "\uFFE2" => "\u00AC",	# FULLWIDTH NOT SIGN -> NOT SIGN
  }
  STRICT_TO_WINDOWS = WINDOWS_TO_STRICT.invert

  def self.charset_name(name)
    case name.to_s
    when /\A(?:ASCII|US-ASCII)\z/i then 'US-ASCII'
    when /\A(?:SJIS|Shift_JIS|SHIFT-JIS|Windows-31J|CP932)\z/i then 'Windows-31J'
    else name.to_s
    end
  end

  def self.jis_x0201?(name)
    name.to_s =~ /\A(?:SJIS|Shift_JIS|SHIFT-JIS|Windows-31J|CP932)\z/i ? true : false
  end

  # Map a logical charset name to the Ruby Encoding used for the result.
  # Shift_JIS/ISO-2022-JP data is tagged as Windows-31J so that it stays
  # compatible with qwikWeb's Shift_JIS literals and page data.
  def self.encoding_for(name)
    case name.to_s
    when /\A(?:Shift_JIS|SJIS|Windows-31J|CP932|ISO-2022-JP)\z/i
      Encoding::Windows_31J
    when /\A(?:ASCII|US-ASCII)\z/i
      Encoding::US_ASCII
    else
      begin
        Encoding.find(name)
      rescue ArgumentError
        Encoding::ASCII_8BIT
      end
    end
  end

  def self.map_chars(str, table)
    return str if table.empty?
    str.gsub(Regexp.union(table.keys)) { |ch| table[ch] }
  end

  # Return [first character, rest] for +str+, which is in +encoding+.
  # If the bytes are not valid in that encoding, consume one byte so the
  # caller can replace it and try again.
  def self.consume_one(str, encoding)
    str = str.to_s.dup.force_encoding(Encoding::ASCII_8BIT)
    return ['', ''] if str.empty?
    max = [str.bytesize, 8].min
    (1..max).each do |n|
      prefix = str.byteslice(0, n)
      if prefix.dup.force_encoding(encoding).valid_encoding?
        return [prefix, str.byteslice(n..-1).to_s.b]
      end
    end
    return [str.byteslice(0, 1).to_s.b, str.byteslice(1..-1).to_s.b]
  end

  # Convert a whole String.  Raises Iconv::IllegalSequence or
  # Iconv::InvalidCharacter on a conversion error.
  def self.conv(to, from, str)
    new(to, from).iconv(str)
  end

  # Convert as much as possible, replacing unconvertible characters.
  def self.convert_with_replacement(to, from, str, replace = '?')
    iconv = new(to, from)
    out = ''.b
    input = str.to_s.dup.force_encoding(Encoding::ASCII_8BIT)
    begin
      out << iconv.iconv(input).b
    rescue IllegalSequence, InvalidCharacter => e
      out << e.success.b
      ch, input = consume_one(e.failed, iconv.source_encoding)
      out << replace.to_s.b
      retry
    end
    out.set_charset(to)
    out.force_encoding(encoding_for(to))
  end

  def initialize(to, from)
    @to_name = to.to_s
    @from_name = from.to_s
    @to = self.class.charset_name(to)
    @from = self.class.charset_name(from)
  end

  attr_reader :to, :from

  def source_encoding
    Encoding.find(@from)
  end

  def iconv(str)
    str = str.to_s.dup.force_encoding(Encoding::ASCII_8BIT)
    begin
      convert_whole(str)
    rescue Encoding::InvalidByteSequenceError => e
      success, failed = split_error(str, e)
      raise InvalidCharacter.new(success, failed)
    rescue Encoding::UndefinedConversionError => e
      success, failed = split_error(str, e)
      raise IllegalSequence.new(success, failed)
    end
  end

  def close
    ''
  end

  private

  # Decode to UTF-8, then encode to the destination.  This keeps the
  # strict JIS mappings (and the historical tilde/overline behaviour)
  # while still accepting CP932-only characters.
  def convert_whole(bytes)
    src = bytes.to_s.dup.force_encoding(Encoding::ASCII_8BIT)
    if self.class.jis_x0201?(@from_name)
      utf8 = src.force_encoding('Windows-31J').encode('UTF-8')
      utf8 = utf8.gsub('~', "\u203E")
      utf8 = self.class.map_chars(utf8, WINDOWS_TO_STRICT)
    elsif @from == 'UTF-8'
      utf8 = src.force_encoding('UTF-8')
      if ! utf8.valid_encoding?
        raise Encoding::InvalidByteSequenceError.new('invalid byte sequence in UTF-8')
      end
    else
      utf8 = src.force_encoding(@from).encode('UTF-8')
    end

    if self.class.jis_x0201?(@to_name)
      utf8 = utf8.gsub("\u203E", '~')
      utf8 = self.class.map_chars(utf8, STRICT_TO_WINDOWS)
      out = utf8.encode('Windows-31J')
    else
      out = utf8.encode(@to)
    end
    out.force_encoding(self.class.encoding_for(@to))
  end

  # Encoding exceptions do not directly give the byte position in the
  # original String.  Walk the String and find the first character which
  # cannot be converted.
  def split_error(str, original_error)
    converted = ''.b
    remaining = str.to_s.dup.force_encoding(Encoding::ASCII_8BIT)
    encoding = source_encoding
    until remaining.empty?
      ch, rest = self.class.consume_one(remaining, encoding)
      break if ch.nil? || ch.empty?
      begin
        converted << convert_whole(ch).b
      rescue Encoding::InvalidByteSequenceError, Encoding::UndefinedConversionError
        return [converted, remaining]
      end
      remaining = rest
    end

    return [original_error.success.to_s.b, original_error.failed.to_s.b]
  rescue ArgumentError
    return [original_error.success.to_s.b, original_error.failed.to_s.b]
  end
end
