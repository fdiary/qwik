# -*- coding: utf-8 -*-
# Copyright (C) 2003-2006 Kouichirou Eto, All rights reserved.
# This is free software with ABSOLUTELY NO WARRANTY.
# You can redistribute it and/or modify it under the terms of the GNU GPL 2.

require 'kconv'
require 'qwik/compat/iconv'

$LOAD_PATH.unshift '..' unless $LOAD_PATH.include? '..'
require 'qwik/compat'

class String
  # ============================== conversion
  #
  # Ruby 1.8 treated Strings as byte sequences.  Ruby 1.9 and later
  # attach an encoding to every String, so conversions have to be done
  # explicitly with String#encode instead of the old kconv/iconv
  # extensions.

  # Decode a String which is known to be in +from+, and return it in
  # +to+.  Invalid bytes and characters which cannot be represented in
  # the destination encoding are replaced with '?', as the old Iconv
  # wrapper in this file did.
  def convert_charset(to, from, replace = '?')
    out = Iconv.convert_with_replacement(to, from, self, replace)
    return out
  end

  # ============================== kconv
  def sjistoeuc
    self.convert_charset('EUC-JP', 'Shift_JIS').set_euc
  end

  def euctosjis
    self.convert_charset('Shift_JIS', 'EUC-JP').set_sjis
  end

  def sjistojis
    self.convert_charset('ISO-2022-JP', 'Shift_JIS').set_jis
  end

  def jistosjis
    self.convert_charset('Shift_JIS', 'ISO-2022-JP').set_sjis
  end

  def euctojis
    self.convert_charset('ISO-2022-JP', 'EUC-JP').set_jis
  end

  def jistoeuc
    self.convert_charset('EUC-JP', 'ISO-2022-JP').set_euc
  end

  # ============================== iconv
  def sjistou8;	Iconv.iconv_to_from('UTF-8', 'Shift_JIS', self)	end
  def u8tosjis;	Iconv.iconv_to_from('Shift_JIS', 'UTF-8', self)	end
  def euctou8;	Iconv.iconv_to_from('UTF-8', 'EUC-JP', self)	end
  def u8toeuc;	Iconv.iconv_to_from('EUC-JP', 'UTF-8', self)	end
  def jistou8;	Iconv.iconv_to_from('UTF-8', 'ISO-2022-JP', self)	end
  def u8tojis
    iconv = Iconv.new('ISO-2022-JP', 'UTF-8')
    out = iconv.iconv(self)+iconv.close
    out.set_charset('ISO-2022-JP')
    out
  end

  # ============================== charset
  def set_charset(charset)
    @charset = charset
    return self
  end

  def charset
    return @charset if defined?(@charset)
    return nil
  end

  def set_utf8;	set_charset('UTF-8')		end
  def set_sjis;	set_charset('Shift_JIS')	end
  def set_euc;	set_charset('EUC-JP')		end
  def set_jis;	set_charset('ISO-2022-JP')	end

  KCONV_TO_CHARSET = {
   #Kconv::AUTO		=> '?',
    Kconv::JIS		=> 'ISO-2022-JP',
    Kconv::EUC		=> 'EUC-JP',
    Kconv::SJIS		=> 'Shift_JIS',
   #Kconv::BINARY	=> '?BINARY',
   #Kconv::NOCONV	=> '?NOCONV',
    Kconv::ASCII	=> 'ASCII',
    Kconv::UTF8		=> 'UTF-8',
    Kconv::UTF16	=> 'UTF-16',
    Kconv::UTF32	=> 'UTF-32',
   #Kconv::UNKNOWN	=> '?',
  }

  def guess_charset
    kconv_charset = Kconv::guess(self)
    charset = KCONV_TO_CHARSET[kconv_charset]
    if charset.nil? && kconv_charset.is_a?(Encoding)
      # Recent versions of kconv return an Encoding instead of one of
      # the old Kconv constants.
      charset = case kconv_charset.name
		when 'Windows-31J', 'Shift_JIS'	then 'Shift_JIS'
		when 'UTF-8'			then 'UTF-8'
		when 'EUC-JP'			then 'EUC-JP'
		when 'ISO-2022-JP'		then 'ISO-2022-JP'
		when 'US-ASCII'			then 'ASCII'
		when 'UTF-16'			then 'UTF-16'
		when 'UTF-32'			then 'UTF-32'
		end
    end
    if /\A\?/ =~ charset
      #p kconv_charset, charset
    end
    return charset
  end

  def guess_charset!
    set_charset(self.guess_charset)
    return self
  end

  # tosjis is used in kconv.rb
  def to_sjis
    raise 'Undefined charset.' if self.charset.nil?
    case self.charset
    when 'ASCII';	return self
    when 'UTF-8';	return self.u8tosjis
    when 'Shift_JIS';	return self
    when 'EUC-JP';	return self.euctosjis
    when 'ISO-2022-JP';	return self.jistosjis
    end
    raise 'Unknown charset.'
  end

  # toeuc is used in kconv.rb
  def to_euc
    raise 'Undefined charset.' if self.charset.nil?
    case self.charset
    when 'ASCII';	return self
    when 'UTF-8';	return self.u8toeuc
    when 'Shift_JIS';	return self.sjistoeuc
    when 'EUC-JP';	return self
    when 'ISO-2022-JP';	return self.jistoeuc
    end
    raise 'Unknown charset.'
  end

  # tojis is used in kconv.rb
  def to_jis
    raise 'Undefined charset.' if self.charset.nil?
    case self.charset
    when 'ASCII';	return self
    when 'UTF-8';	return self.u8tojis
    when 'Shift_JIS';	return self.sjistojis
    when 'EUC-JP';	return self.euctojis
    when 'ISO-2022-JP';	return self
    end
    raise 'Unknown charset.'
  end

  # Convert to UTF-8.  The source charset is the one set with
  # set_charset, if known; otherwise it is guessed with kconv.
  #
  # Guessing is ambiguous: Shift_JIS data whose bytes happen to be valid
  # UTF-8 is treated as UTF-8.  Callers which know that their data is
  # legacy must set the charset first (qwikWeb does this for stored pages
  # with a '.legacy_charset' marker).
  def to_utf8
    # Already UTF-8 text (for example a decoded mail header).  ASCII-only
    # strings are left to the charset guesser because they may still be
    # ISO-2022-JP or Shift_JIS data.
    if self.encoding == Encoding::UTF_8 && !self.ascii_only? &&
        self.valid_encoding? &&
        (self.charset.nil? || self.charset == 'UTF-8')
      return self
    end
    charset = self.charset
    charset = self.guess_charset if charset.nil?
    case charset
    when 'ASCII';	return self.dup.force_encoding(Encoding::US_ASCII)
    when 'UTF-8';	return self.dup.force_encoding(Encoding::UTF_8)
    when 'Shift_JIS';	return self.sjistou8
    when 'EUC-JP';	return self.euctou8
    when 'ISO-2022-JP';	return self.jistou8
    end
    raise 'Unknown charset.'
  end

  # Some use case.
  alias set_mail_charset	set_utf8
  alias set_page_charset	set_utf8	# This can be changed.
  alias set_sourcecode_charset	set_utf8	# This can be changed.
  alias set_xml_charset		set_utf8
  alias set_url_charset		set_utf8
  alias set_filename_charset	set_utf8

  alias to_mail_charset		to_utf8
  alias to_page_charset		to_utf8
  alias to_xml_charset		to_utf8
  alias to_url_charset		to_utf8
  alias to_filename_charset	to_utf8

  def page_to_xml
    self.set_page_charset.to_xml_charset
  end
end

class Iconv
  UNKNOWN_CHARACTER = '?'

  def self.iconv_to_from(to, from, str)
    iconv = Iconv.new(to, from)
    out = ''.b
    input = str.to_s.dup.force_encoding(Encoding::ASCII_8BIT)
    begin
      out << iconv.iconv(input).b
    rescue Iconv::IllegalSequence, Iconv::InvalidCharacter => e
      out << e.success.b
      ch, input = Iconv.consume_one(e.failed, Encoding.find(from))
      out << UNKNOWN_CHARACTER.b
      retry
    end
    out.set_charset(to)
    return out.force_encoding(Iconv.encoding_for(to))
  end

  def self.iconv_to_utf8(from, str)
    to = 'UTF-8'
    iconv = Iconv.new(to, from)
    out = ''.b
    input = str.to_s.dup.force_encoding(Encoding::ASCII_8BIT)
    begin
      out << iconv.iconv(input).b
    rescue Iconv::IllegalSequence, Iconv::InvalidCharacter => e
      out << e.success.b
      ch, input = Iconv.consume_one(e.failed, Encoding.find(from))
      u = nil
      begin
        u = ch.dup.force_encoding(Encoding.find(from)).unpack('U').first
      rescue ArgumentError
        u = nil
      end
      if u && respond_to?(:unknown_unicode_handler)
        out << unknown_unicode_handler(u).b
      else
        out << UNKNOWN_CHARACTER.b
      end
      retry
    end
    out.set_charset(to)
    return out.force_encoding(Encoding::UTF_8)
  end

  def self.unknown_unicode_handler (u)
    return sprintf("&#x%04x;", u)
  end
end

module Charset
  UTF8 = 'utf-8'
end

if $0 == __FILE__
  require 'test/unit'
  $test = true
end

if defined?($test) && $test
  class TestUtilCharset < Test::Unit::TestCase
    def test_kconv
      sjis = 'あ'.u8tosjis
      euc = 'あ'.u8toeuc
      jis = 'あ'.u8tojis

      # test_sjistoeuc
      assert_equal "\244\242", sjis.sjistoeuc
      assert_equal 'EUC-JP', sjis.sjistoeuc.charset

      # test_euctosjis
      assert_equal "\202\240", euc.euctosjis
      assert_equal 'Shift_JIS', euc.euctosjis.charset

      # test_sjistojis
      assert_equal "\e$B$\"\e(B", sjis.sjistojis
      assert_equal 'ISO-2022-JP', sjis.sjistojis.charset

      # test_jistosjis
      assert_equal "\202\240", jis.jistosjis
      assert_equal 'Shift_JIS', jis.jistosjis.charset

      # test_euctojis
      assert_equal "\e$B$\"\e(B", euc.euctojis
      assert_equal 'ISO-2022-JP', euc.euctojis.charset

      # test_jistoeuc
      assert_equal "\244\242", jis.jistoeuc
      assert_equal 'EUC-JP', jis.jistoeuc.charset

      # test_some_characters
      assert_equal "\e$B4A;z\e(B", '漢字'.u8tosjis.sjistojis
    end

    def test_iconv
      assert_equal '字', '字'.u8tosjis.sjistou8
      assert_equal '字', '字'.u8toeuc.euctou8
      assert_equal '字', '字'.u8tojis.jistou8

      # test_sjistou8
      assert_equal 'あ', 'あ'.u8tosjis.sjistou8
      assert_equal 'UTF-8', 'あ'.u8tosjis.sjistou8.charset

      assert_equal "\342\200\276", '~'.u8tosjis.sjistou8

      # test_u8tosjis
      assert_equal "\202\240", 'あ'.u8tosjis
      assert_equal 'Shift_JIS', 'あ'.u8tosjis.charset

      # test_sjistoeuc
      assert_equal "\244\242", 'あ'.u8tosjis.sjistoeuc
      assert_equal 'EUC-JP', 'あ'.u8tosjis.sjistoeuc.charset

      # test_euctou8
      assert_equal 'あ', 'あ'.u8toeuc.euctou8
      assert_equal 'UTF-8', 'あ'.u8toeuc.euctou8.charset

      # test_u8toeuc
      assert_equal "\244\242", 'あ'.u8toeuc
      assert_equal 'EUC-JP', 'あ'.u8toeuc.charset

      # test_sjistojis
      assert_equal "\e$B$\"\e(B", 'あ'.u8tosjis.sjistojis
      assert_equal 'ISO-2022-JP', 'あ'.u8tosjis.sjistojis.charset

      # test_jistou8
      assert_equal 'あ', 'あ'.u8tojis.jistou8
      assert_equal 'UTF-8', 'あ'.u8tojis.jistou8.charset

      # test_u8tojis
      assert_equal "\e$B$\"\e(B", 'あ'.u8tojis
      assert_equal 'ISO-2022-JP', 'あ'.u8tojis.charset

      # test_illegal_sequence
      # last \202 is illegal
      assert_equal "\202\240?", "\343\201\202\202".u8tosjis
      # first \202 is illegal
      assert_equal "?\202\240", "\202\343\201\202".u8tosjis

      # test_annoying_character
      assert_equal "\343\200\234", '～'.u8tosjis.sjistou8
      assert_equal "\201\140", "\343\200\234".u8tosjis
    end

    def test_charset
      s = "\202\240"
      assert_equal nil, s.charset
      assert_equal "\202\240", s.set_charset('Shift_JIS')
      assert_equal 'Shift_JIS', s.charset

      # test_guess
      assert_equal 'UTF-8', "\343\201\202".guess_charset
      assert_equal 'Shift_JIS', "\202\240".guess_charset	# あ
#      assert_equal 'EUC-JP', "\244\242".guess_charset
      assert_equal 'ISO-2022-JP', "\e$B$\"\e(B".guess_charset

      # test_to
      s = "\202\240".set_sjis
      assert_equal "\343\201\202", s.to_utf8
      assert_equal "\202\240", s.to_sjis
      assert_equal "\244\242", s.to_euc
      assert_equal "\e$B$\"\e(B", s.to_jis
    end

    def test_bug
      # $KCODE = 'u'
      assert_equal "~", "~".to_utf8
      assert_equal "\342\200\276", "~".set_sjis.to_utf8	# annoying...
      #assert_equal "\343\200\234", "～".to_utf8
      #assert_equal "\343\200\234", "～".set_sjis.to_utf8
    end

    def test_utf8_guess
      # UTF-8 text which kconv cannot guess (4 byte characters).
      assert_equal "テスト😀", "テスト😀".to_utf8

      # Legacy Shift_JIS data which is not valid UTF-8 is converted.
      assert_equal 'あ', "あ".u8tosjis.to_utf8

      # Ambiguous data: "\xC3\xA9" is valid EUC-JP, Shift_JIS and UTF-8.
      # Without a charset, the guesser decides (EUC-JP here).
      ambiguous = "\xC3\xA9".b
      assert_equal '辿', ambiguous.to_utf8
      # When the charset is known, it is used.
      assert_equal '辿', ambiguous.set_charset('EUC-JP').to_utf8
      assert_equal 'ﾃｩ', ambiguous.set_charset('Shift_JIS').to_utf8
      assert_equal 'é', ambiguous.set_charset('UTF-8').to_utf8
    end
  end
end
