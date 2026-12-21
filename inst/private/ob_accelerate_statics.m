function [statics, graph] = ob_accelerate_statics (model, t, options, compiled = [])
  % Static result fields of an accelerated run, from an initialized context.
  %
  %   statics = ob_accelerate_statics (model, t, options)
  %
  % The static result fields (order, signal map, compiled model, ...) come
  % from an interpreted context that is only initialized, never stepped.
  % Its current values also give the output shapes of user Functions, and
  % its nested clocks (rates and paths only) the inner-clock schedule.
  % Initializing evaluates every block once at t(1), user Functions
  % included.  Shared by accelerate = true and accelerate = 'engine' (which
  % passes the options with accelerate = true).
  % Conditional bodies need the runtime's initial-output expansion.
  graph = [];
  if (isempty (compiled) || any (strcmp ({compiled.flat.blocks.type}, 'Conditional Subsystem')))
    runtime = ob_runtime_engine ('init', model, t(1), options);
  else
    runtime = ob_runtime_engine ('init-compiled', model, t(1), options, compiled);
    % Only reuse the ordering of this exact compilation. The exporter
    % must still reject cycles accepted by the interpreted runtime.
    if (nargout > 1 && isempty (runtime.model.algebraic_loops))
      graph = struct ('order', runtime.order, 'edges', runtime.edges, 'stateful', runtime.stateful);
    endif
  endif
  statics = struct ('order', runtime.order, 'signal_map', {runtime.signal_map}, ...
                    'block_paths', {runtime.block_paths}, 'model', {runtime.model}, ...
                    'rates', runtime.rates, 'events', {runtime.events}, ...
                    'inherited', runtime.inherited, 'explicit', runtime.explicit, ...
                    'current', {runtime.current}, 'nested_clocks', {runtime.nested_clocks});
endfunction
