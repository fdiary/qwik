# -*- coding: utf-8 -*-
#
# Compatibility helpers for running qwikWeb on modern Ruby.
#
# qwikWeb was written for Ruby 1.8.  Most of the code assumes that a
# String is simply a byte sequence, and it uses a few APIs which have
# been removed from Ruby since then.  Keep those APIs here instead of
# scattering small compatibility hacks throughout the application.

# Ruby 1.8 had separate Fixnum/Bignum classes.  Some old code and tests
# still refer to them.
Fixnum = Integer unless defined?(Fixnum)
Bignum = Integer unless defined?(Bignum)

class File
  # File.exists? was removed in Ruby 3.2.
  class << self
    alias exists? exist? unless respond_to?(:exists?)
  end
end

class Dir
  class << self
    alias exists? exist? unless respond_to?(:exists?)
  end
end

class Regexp
  class << self
    unless method_defined?(:__qwik_original_new)
      alias __qwik_original_new new

      # Regexp.new(pattern, options, lang) was the Ruby 1.8 API.  The
      # third argument selected the encoding ('n', 'e', 's' or 'u').
      def new(*args, &block)
        if args.length >= 3
          pattern, options, lang = args
          encoding = case lang.to_s.downcase
                     when 'n' then Encoding::ASCII_8BIT
                     when 'e' then Encoding::EUC_JP
                     when 's' then Encoding::Windows_31J
                     when 'u' then Encoding::UTF_8
                     end
          if encoding && pattern.respond_to?(:force_encoding)
            pattern = pattern.dup.force_encoding(encoding)
          end
          args = [pattern, options || 0]
        end
        __qwik_original_new(*args, &block)
      end
    end
  end
end

begin
  require 'uri'

  # URI.escape/unescape were removed from the uri library.
  module URI
    class << self
      unless respond_to?(:escape)
        def escape(str, unsafe = nil)
          if unsafe
            URI::DEFAULT_PARSER.escape(str, unsafe)
          else
            URI::DEFAULT_PARSER.escape(str)
          end
        end
      end

      unless respond_to?(:unescape)
        def unescape(str, unsafe = nil)
          if unsafe
            URI::DEFAULT_PARSER.unescape(str, unsafe)
          else
            URI::DEFAULT_PARSER.unescape(str)
          end
        end
      end
    end
  end
rescue LoadError
end

class String
  # String#each was an alias of String#each_line in Ruby 1.8.
  unless method_defined?(:each)
    def each(*args, &block)
      return enum_for(:each_line, *args) unless block
      each_line(*args, &block)
    end
  end

  # String#to_a used to split the String into lines.
  unless method_defined?(:to_a)
    def to_a
      lines
    end
  end

  # String included Enumerable in Ruby 1.8.  A few call sites use map
  # over the lines of a String.
  unless method_defined?(:map)
    def map(&block)
      return enum_for(:map) unless block
      to_a.map(&block)
    end
  end
  alias collect map unless method_defined?(:collect)

  # Ruby 1.8 counted bytes by default ($KCODE was 'NONE').  A lot of the
  # legacy code depends on that, while qwikWeb provides mb_length when it
  # really wants a character count.
  unless method_defined?(:__qwik_original_size)
    alias __qwik_original_size size
    alias __qwik_original_length length
    def size
      bytesize
    end
    def length
      bytesize
    end
  end

  # Concatenating Strings with different encodings used to be a simple
  # byte concatenation.  Modern Ruby raises instead, so fall back to the
  # old behaviour when the encodings are incompatible.
  unless method_defined?(:__qwik_original_plus)
    alias __qwik_original_plus +
    def +(other)
      __qwik_original_plus(other)
    rescue Encoding::CompatibilityError
      raise unless other.is_a?(String)
      (b + other.b).force_encoding(encoding)
    end
  end

  # String included Enumerable in Ruby 1.8, which provided this method.
  unless method_defined?(:each_with_index)
    def each_with_index(*args, &block)
      return enum_for(:each_with_index, *args) unless block
      each_line.with_index(*args, &block)
      self
    end
  end

  # Ruby 1.8 compared String objects as byte sequences.  Modern Ruby
  # considers the encoding too, which breaks comparisons between data
  # read from old Shift_JIS files and UTF-8 string literals.
  unless method_defined?(:__qwik_original_eq)
    alias __qwik_original_eq ==
    def ==(other)
      return true if equal?(other)
      return false unless other.is_a?(String)
      return __qwik_original_eq(other) if encoding == other.encoding
      b == other.b
    end
  end
end

class Object
  # Object taint support was removed in Ruby 3.2.
  def tainted?
    false
  end

  def taint
    self
  end

  def untaint
    self
  end
end

# qwikWeb stores its pages in Shift_JIS, and its source files are also
# encoded in Shift_JIS.  Use Windows-31J for both so that literals and
# data read from files share one ASCII-compatible encoding.
begin
  Encoding.default_external = Encoding::Windows_31J
rescue ArgumentError
  Encoding.default_external = Encoding::SHIFT_JIS
end

begin
  require 'timeout'
  TimeoutError = Timeout::Error unless defined?(TimeoutError)

  module Kernel
    # Kernel#timeout was provided by the old timeout library.  It is now
    # Timeout.timeout.
    unless private_method_defined?(:timeout)
      def timeout(sec, klass = nil, &block)
        Timeout.timeout(sec, klass, &block)
      end
      private :timeout
    end
  end
rescue LoadError
end

begin
  require 'kconv'

  class String
    # kconv tags its result as Shift_JIS, while qwikWeb's own string
    # literals are Windows-31J.  Use the same superset as the literals so
    # that regexp and concatenation operations stay compatible.
    def tosjis
      Kconv.kconv(self, Kconv::SJIS).force_encoding(Encoding::Windows_31J)
    end
  end
rescue LoadError
end

begin
  require 'rexml/text'

  # REXML validates text with UTF-8 regular expressions.  qwikWeb feeds
  # it Shift_JIS bytes (through the htree gem), which Ruby 1.8 accepted
  # because regular expressions worked on bytes.  Validate a UTF-8 copy
  # instead of raising, and leave the original String untouched.
  module REXMLTextCheckCompat
    def check(string, pattern = nil, doctype = nil)
      if string.is_a?(String) && !string.ascii_only? &&
	  string.encoding != Encoding::UTF_8
	begin
	  return super(string.encode(Encoding::UTF_8), pattern, doctype)
	rescue EncodingError
	  return string
	end
      end
      super
    end
  end
  REXML::Text.singleton_class.prepend(REXMLTextCheckCompat)
rescue LoadError
end

class Array
  # Ruby 1.8 aliased Array#to_s to join.  A few old call sites (notably
  # String#mb_substring) still depend on that.
  unless method_defined?(:__qwik_original_to_s)
    alias __qwik_original_to_s to_s
    def to_s
      join
    end
  end
end
