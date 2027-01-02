function [yes, path] = ob_stop_requested (runtime)
  % Is the input of a Stop Simulation block nonzero at the current time? Any
  % element counts, and so does NaN. PATH is the public path of the block.
  % A block in a conditional subsystem keeps its last input while the
  % subsystem is idle. That input is zero, or the run had ended before.
  yes = false; path = [];
  if (! isfield (runtime, 'stops')), return; endif
  for id = runtime.stops.blocks
    value = runtime.current{id};
    if (any (value(:) != 0))
      yes = true; path = runtime.block_paths{id};
      return;
    endif
  endfor
  for id = runtime.stops.bodies
    state = runtime.states{id};
    if (! state.initialized), continue; endif
    [yes, inner] = ob_stop_requested (state.child);
    if (yes)
      path = [runtime.block_paths{id}(1:end-1) inner];
      return;
    endif
  endfor
endfunction
