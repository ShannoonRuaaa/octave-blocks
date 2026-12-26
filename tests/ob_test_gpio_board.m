classdef ob_test_gpio_board < handle
  % Test fixture: no package lookup, socket, filesystem or real pins.
  properties
    AvailableDigitalPins = [17 27 23];
    modes = repmat ({'unset'}, 1, 54);
    bits = [0 1 0];
    count = 0;
    written = [];
    configured = {};
    fail_write = false;
    fail_output = [];
    fail_release = [];
  endproperties
  methods
    function mode = configurePin (board, pin, varargin)
      if (! isempty (varargin))
        if (isequal (pin,board.fail_output) && strcmp (varargin{1},'digitaloutput'))
          error ('fake:ConfigureFailure', 'Cannot configure output');
        endif
        if (isequal (pin,board.fail_release) && strcmp (varargin{1},'digitalinput'))
          error ('fake:ReleaseFailure', 'Cannot reset output');
        endif
        board.modes{pin+1} = varargin{1};
        board.configured(end+1,:) = {pin, varargin{1}};
      endif
      mode = board.modes{pin+1};
    endfunction
    function v = readDigitalPin (board, pin)
      assert (strcmp (board.modes{pin+1}, 'digitalinput'));
      board.count += 1; v = board.bits(board.count);
    endfunction
    function writeDigitalPin (board, pin, v)
      assert (strcmp (board.modes{pin+1}, 'digitaloutput'));
      if (board.fail_write), error ('fake:WriteFailure', 'Dropped connection'); endif
      board.written(end+1,:) = [pin v];
    endfunction
  endmethods
endclassdef
