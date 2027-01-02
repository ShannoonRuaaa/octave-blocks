function log = ob_raspi_loop (model, t, input_pins, output_pins, live, allow, board, stop = [])
  % Drive the ordinary interpreted runtime; never access GPIO in a solver stage.
  % A package-internal seam lets tests check physical-call ordering with a fake.
  if (! isnumeric (t) || ! isreal (t) || ! isvector (t) || isempty (t))
    error ('octave_blocks:RaspiTimes', 'Supply finite, strictly increasing sample times.');
  endif
  t = full (double (t(:)));
  if (! all (isfinite (t)) || any (diff (t) <= 0) || any (! isfinite (diff (t))))
    error ('octave_blocks:RaspiTimes', 'Supply finite, strictly increasing sample times.');
  endif
  input_pins = pins (input_pins); output_pins = pins (output_pins);
  mapped = [input_pins output_pins];
  if (isempty (mapped) || numel (unique (mapped)) != numel (mapped))
    error ('octave_blocks:RaspiPins', 'Map at least one GPIO and use each BCM pin only once.');
  endif
  if (live && ! isempty (output_pins) && ! allow)
    error ('octave_blocks:RaspiWritesDisabled', 'Live Outports require explicit allow_writes=true.');
  endif
  ni = numel (input_pins); no = numel (output_pins);
  if (live)
    % Never use serialized board handles or hardware permissions from MODEL.
    model.inputs = repmat ({ob_input_signal(t(1), 0)}, 1, ni);
  endif
  [~, ~, source] = ob_validate_model (model, true);
  out = find (strcmp ({model.blocks.type}, 'Outport'));
  [~, order] = sort ([model.blocks(out).value]); out = out(order);
  if (numel (source) != ni || numel (out) != no)
    error ('octave_blocks:RaspiPorts', 'Supply one BCM pin per numbered root Inport and Outport.');
  endif
  if (ob_has_stop (model))
    error ('octave_blocks:unsupported_block', 'A Stop Simulation block is not supported on a board; use the STOP argument.');
  endif
  % Compile before touching the board. The first hit waits for input sample 1.
  runtime = ob_runtime_engine ('init-static', model, t(1), ob_solver_options ());
  log = struct ('mode', 'mock', 't', t, 'inputs', zeros (numel (t), ni), ...
                'outputs', zeros (numel (t), no), 'input_pins', input_pins, ...
                'output_pins', output_pins, 'elapsed', []);
  log.stopped = false;
  log.release_errors = {};
  if (! isempty (stop) && stop_now (stop))
    log = truncate_log (log,0,live);
    return;
  endif
  acquired = [];
  release_errors = {};
  completed = false;
  unwind_protect
    if (live)
      if (isa (board,'ob_gpiod_board')), connect (board); endif
      if (! all (ismember (mapped, board.AvailableDigitalPins)))
        error ('octave_blocks:RaspiPins', 'A mapped BCM pin is unavailable on this board.');
      endif
      for pin = mapped
        if (! strcmpi (configurePin (board, pin), 'unset'))
          error ('octave_blocks:RaspiPinBusy', 'BCM %d is already reserved on this connection.', pin);
        endif
      endfor
      for pin = input_pins
        acquired(end+1) = pin;
        configurePin (board, pin, 'digitalinput');
      endfor
      log.mode = 'live'; log.elapsed = zeros (size (t));
      clock = tic ();
    endif
    for k = 1:numel (t)
      cancelled = false;
      if (live && k > 1)
        % Poll a stop request during long waits, never during a pin write.
        wait = t(k) - t(k-1) - (toc (clock) - log.elapsed(k-1));
        while (wait > 0)
          if (isempty (stop)), pause (wait); break; endif
          if (stop_now (stop)), cancelled = true; break; endif
          pause (min (.05,wait));
          wait = t(k) - t(k-1) - (toc (clock) - log.elapsed(k-1));
        endwhile
      endif
      if (cancelled || (k > 1 && ! isempty (stop) && stop_now (stop)))
        log = truncate_log (log,k-1,live);
        break;
      endif
      if (live), log.elapsed(k) = toc (clock); endif
      rows = max (1, k-1):k;
      for p = 1:ni
        if (live), value = readDigitalPin (board, input_pins(p));
        else value = ob_input_value (source{p}, t(k)); endif
        log.inputs(k,p) = bit_value (value, 'input', input_pins(p));
        % Keep the old bit throughout the previous integration interval.
        % At the right endpoint the major hit sees the newly acquired bit.
        runtime.model.inputs{p} = ob_input_signal (t(rows), log.inputs(rows,p));
      endfor
      if (k == 1), runtime = ob_runtime_engine ('init-hit', runtime);
      else runtime = ob_runtime_step (runtime, t(k)); endif
      for p = 1:no
        value = ob_runtime_outputs (runtime, out(p));
        log.outputs(k,p) = bit_value (value, 'output', output_pins(p));
      endfor
      % Validate the whole row before enabling or writing any output.
      if (live)
        if (k == 1)
          % A failure to configure a later pin must abort the first row
          % before any writeDigitalPin call.
          for pin = output_pins
            acquired(end+1) = pin;
            configurePin (board, pin, 'digitaloutput');
          endfor
        endif
        for p = 1:no
          writeDigitalPin (board, output_pins(p), log.outputs(k,p));
        endfor
      endif
    endfor
    completed = true;
  unwind_protect_cleanup
    for pin = fliplr (acquired)
      try
        % 'unset' alone only clears a software reservation in raspi 0.0.3.
        configurePin (board, pin, 'digitalinput');
        configurePin (board, pin, 'unset');
      catch err
        release_errors{end+1} = sprintf ('BCM %d: %s', pin, err.message);
      end_try_catch
    endfor
    % Finish every release attempt even if warnings are treated as errors.
    log.release_errors = release_errors;
    if (! isempty (release_errors))
      try
        warning ('octave_blocks:RaspiRelease', 'Could not release %s', strjoin (release_errors, ', '));
      catch err
        % Keep an in-flight acquisition or write failure as the primary error.
        if (completed), rethrow (err); endif
        fprintf (2, '%s\n', err.message);
      end_try_catch
    endif
  end_unwind_protect
endfunction

function yes = stop_now (stop)
  yes = stop ();
  if (! islogical (yes) || ! isscalar (yes))
    error ('octave_blocks:RaspiOptions','stop_requested must return one logical value.');
  endif
endfunction

function log = truncate_log (log,n,live)
  log.stopped = true;
  if (live), log.mode = 'live'; log.elapsed = reshape (log.elapsed(1:n),n,1); endif
  log.t = log.t(1:n,:);
  log.inputs = log.inputs(1:n,:);
  log.outputs = log.outputs(1:n,:);
endfunction

function v = pins (v)
  if (! isnumeric (v) || ! isreal (v) || issparse (v) || (! isvector (v) && ! isequal (size (v), [0 0])) ...
      || any (! isfinite (v(:))) || any (v(:) < 0 | v(:) > 53 | v(:) != fix (v(:))))
    error ('octave_blocks:RaspiPins', 'Use a vector of integer BCM GPIO numbers in 0..53 (not header positions).');
  endif
  v = double (v(:)');
endfunction

function b = bit_value (v, direction, pin)
  if ((! isnumeric (v) && ! islogical (v)) || ! isreal (v) || ! isscalar (v) || ! (v == 0 || v == 1))
    error ('octave_blocks:RaspiBit', 'BCM %d %s must be scalar 0 or 1.', pin, direction);
  endif
  b = full (double (v));
endfunction
