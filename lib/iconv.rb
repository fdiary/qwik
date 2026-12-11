# -*- coding: utf-8 -*-
#
# Compatibility loader.
#
# The Iconv replacement now lives in qwik/compat/iconv.rb, but third-party
# libraries (notably htree) still do `require 'iconv'`.  Keep this
# one-line entry point so that they load the qwik implementation.

require 'qwik/compat/iconv'
