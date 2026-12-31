function log = ob_raspi_run (model, t, input_pins, output_pins, options = struct ())
  % Run a host-side digital GPIO diagram, offline unless given a board.
  %
  %   log = ob_raspi_run (model, t, input_pins, output_pins, options)
  %
  % Inputs: t is a strictly increasing vector of sample times in seconds.
  % Numeric BCM pin vectors map root Inport and Outport numbers in order;
  % use [] for an unused direction. Without options the diagram reads its
  % model.inputs at each sample and records outputs without touching pins.
  % Supply options.board (an already-connected raspi object) for live input.
  % Or use options.board = struct ('backend','gpiod','host','local') on Linux.
  % Physical outputs additionally require options.allow_writes = true.
  % An optional stop_requested callback returns true to end between rows.
  % All input and output values must be scalar 0 or 1.
  %
  % Outputs: log.t, log.inputs, log.outputs (one row per sample), pin maps,
  % log.mode and log.elapsed (host seconds at each acquisition, live only).
  % log.release_errors lists any failed pin cleanup attempts.
  % log.stopped reports cancellation. Only completed samples are returned.
  %
  % Example: m = ob_raspi_example (); log = ob_raspi_run (m, 0:.25:1, 17, 27);
  % See doc/RASPBERRY_PI.md for board setup, timing and pin release behavior.
  if (! isstruct (options) || ! isscalar (options) ...
      || ! all (ismember (fieldnames (options), {'board', 'allow_writes', 'stop_requested'})))
    error ('octave_blocks:RaspiOptions', 'GPIO options are board, allow_writes and stop_requested.');
  endif
  stop = [];
  if (isfield (options,'stop_requested'))
    stop = options.stop_requested;
    if (! isa (stop,'function_handle'))
      error ('octave_blocks:RaspiOptions','stop_requested must be a function handle.');
    endif
  endif
  live = isfield (options, 'board');
  allow = false;
  if (isfield (options, 'allow_writes')), allow = options.allow_writes; endif
  if (! islogical (allow) || ! isscalar (allow) || (allow && ! live))
    error ('octave_blocks:RaspiOptions', 'allow_writes must be logical; true requires a board.');
  endif
  board = [];
  if (live && isstruct (options.board))
    board = ob_gpiod_board (options.board);
    guard = onCleanup (@() delete (board));
  elseif (live && (! isa (options.board, 'raspi') || ! isscalar (options.board)))
    error ('octave_blocks:RaspiBoard', 'Load the optional raspi package and supply a connected raspi object.');
  elseif (live)
    board = options.board;
  endif
  log = ob_raspi_loop (model, t, input_pins, output_pins, live, allow, board, stop);
endfunction
