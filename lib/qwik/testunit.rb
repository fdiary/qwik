# Copyright (C) 2003-2006 Kouichirou Eto, All rights reserved.
# This is free software with ABSOLUTELY NO WARRANTY.
# You can redistribute it and/or modify it under the terms of the GNU GPL 2.

#
# A patch to test/unit/ui/console/testrunner.rb
# You can see the elapsed time of each test case.
#

require 'test/unit'
require 'test/unit/ui/console/testrunner'
# Load testrunner.rb at the first to patch it.

module Test
  module Unit
    module UI
      module Console
        class TestRunner
	  # In recent test-unit, output_single(something, color, level)
	  # takes the color as the second argument, so pass the level
	  # as the third one.
	  alias :org_test_started :test_started
          def test_started(name)
            output_single("#{name}: ", nil, VERBOSE)
	    $test_unit_start_time = Time.now
          end

	  alias :org_test_finished :test_finished
          def test_finished(name)
            output_single('.', nil, PROGRESS_ONLY) unless @displayed
	    elapsed_time = Time.now - $test_unit_start_time
	    str = sprintf(' (%0.02f)', elapsed_time)
            output_single(str, nil, VERBOSE) unless @displayed
            nl(VERBOSE)
            @displayed = false
          end
	end
      end
    end

    module Assertions
      alias ok assert
      alias ok_eq assert_equal
      alias eq assert_equal
      alias is assert_equal
    end
  end
end

module Test
  module Unit
    module Assertions
      # Ruby 1.8's test/unit accepted any object as an assertion message.
      # Modern test-unit only accepts Strings, Procs or AssertionMessage
      # objects, so convert the old style messages before delegating.
      alias __qwik_original_assert assert
      def assert(object = NOT_SPECIFIED, message = nil, &block)
        if !message.nil? && !message.is_a?(String) &&
            !message.is_a?(Proc) &&
            !(defined?(AssertionMessage) && message.is_a?(AssertionMessage))
          message = message.to_s
        end
        __qwik_original_assert(object, message, &block)
      end
    end
  end
end
