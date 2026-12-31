classdef ob_gpiod_board < handle
  % One libgpiod session per run. Never persist a board or its permissions.
  properties (SetAccess = private)
    AvailableDigitalPins = [];
    DeviceAddress
    chip
  endproperties
  properties (Access = private)
    writer = -1
    reader = -1
    child = -1
  endproperties
  methods
    function b = ob_gpiod_board (spec)
      if (! isscalar (spec) || ! isfield (spec,'backend') || ! isequal (spec.backend,'gpiod') ...
          || ! all (ismember (fieldnames (spec), {'backend','host','chip'})))
        error ('octave_blocks:RaspiBoard','Expected a gpiod board with optional host and chip.');
      endif
      b.DeviceAddress = 'local';
      b.chip = 'gpiochip0';
      if (isfield (spec,'host')), b.DeviceAddress = spec.host; endif
      if (isfield (spec,'chip')), b.chip = spec.chip; endif
      for value = {b.DeviceAddress,b.chip}
        if (! ischar (value{1}) || rows (value{1}) != 1 || any (isspace (value{1})))
          error ('octave_blocks:RaspiBoard','Invalid GPIO host or chip.');
        endif
      endfor
      if (isempty (regexp (b.DeviceAddress,'^([a-zA-Z0-9_][a-zA-Z0-9_.-]*@)?[a-zA-Z0-9][a-zA-Z0-9.-]*$','once')) ...
          || isempty (regexp (b.chip,'^gpiochip[0-9]+$','once')))
        error ('octave_blocks:RaspiBoard','Use local or [user@]hostname and gpiochipN.');
      endif
    endfunction

    function connect (b)
      script = fullfile (fileparts (mfilename ('fullpath')), 'ob_gpiod.py');
      if (strcmp (b.DeviceAddress,'local'))
        cmd = 'python3'; args = {'-u',script,b.chip};
      else
        % Only validated host and chip identifiers cross the SSH boundary.
        payload = base64_encode (uint8 (fileread (script)));
        run = ['python3 -u -c ''import base64;exec(base64.b64decode("' payload '"))'' ' b.chip];
        cmd = 'ssh';
        args = {'-T','-oBatchMode=yes','-oStrictHostKeyChecking=yes','-oConnectTimeout=5', ...
                '-oServerAliveInterval=5','-oServerAliveCountMax=1',b.DeviceAddress,run};
      endif
      [b.writer,b.reader,b.child] = popen2 (cmd,args);
      if (b.child < 0), error ('octave_blocks:GpioDriver','Cannot start %s.',cmd); endif
      b.AvailableDigitalPins = reshape (b.exchange ('pins'),1,[]);
    endfunction

    function mode = configurePin (b,pin,varargin)
      action = 'mode';
      if (! isempty (varargin)), action = varargin{1}; endif
      mode = b.exchange (sprintf ('%s %d',action,pin));
    endfunction
    function x = readDigitalPin (b,pin)
      x = b.exchange (sprintf ('read %d',pin));
    endfunction
    function writeDigitalPin (b,pin,x)
      b.exchange (sprintf ('write %d %d',pin,x));
    endfunction
    function delete (b)
      if (b.writer >= 0), fclose (b.writer); b.writer = -1; endif
      if (b.reader >= 0), fclose (b.reader); b.reader = -1; endif
      if (b.child > 0)
        started = tic ();
        while (waitpid (b.child,WNOHANG ()) == 0)
          if (toc (started) > 1)
            kill (b.child,15);
            waitpid (b.child);
            break;
          endif
          pause (.01);
        endwhile
        b.child = -1;
      endif
    endfunction
  endmethods
  methods (Access = private)
    function value = exchange (b,request)
      if (b.child <= 0), error ('octave_blocks:GpioDriver','GPIO connection closed.'); endif
      fprintf (b.writer,'%s\n',request);
      fflush (b.writer);
      started = tic ();
      % popen2 is nonblocking. A pipe or SSH read can end inside a JSON
      % value, or just before the newline that terminates the reply.
      line = '';
      while (true)
        fclear (b.reader);
        part = fgets (b.reader);
        if (ischar (part) && ! isempty (part))
          line = [line part];
          if (part(end) == char (10)), break; endif
        elseif (waitpid (b.child,WNOHANG ()) != 0)
          b.child = -1;
          error ('octave_blocks:GpioDriver','GPIO helper exited. Check SSH and python3-libgpiod.');
        endif
        if (toc (started) > 10)
          delete (b);
          error ('octave_blocks:GpioDriver','GPIO helper unavailable. Check SSH, python3-libgpiod and chip access.');
        endif
        pause (.002);
      endwhile
      reply = jsondecode (line);
      if (isfield (reply,'error')), error ('octave_blocks:GpioDriver','%s',reply.error); endif
      value = reply.value;
    endfunction
  endmethods
endclassdef
