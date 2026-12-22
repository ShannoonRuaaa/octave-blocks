function [current, states] = ob_algebraic_solve (model, edges, ids, current, states, time)
  % Solve simultaneous numeric outputs without evaluating lifecycle/state code.
  % Candidate evaluation uses immutable inputs, never a Gauss-Seidel update.
  shapes = cell (1, numel (ids)); counts = zeros (1, numel (ids));
  sources = cell (1, numel (ids));
  cached = isfield(model,'runtime_info') && isstruct(model.runtime_info) ...
           && isscalar(model.runtime_info) && isfield(model.runtime_info,'kind') ...
           && strcmp(model.runtime_info.kind,'octave-blocks-runtime-info-v1') ...
           && isfield(model.runtime_info,'sources') && iscell(model.runtime_info.sources) ...
           && numel(model.runtime_info.sources) == numel(model.blocks);
  for k = 1:numel (ids)
    id = ids(k); guess = states{id};
    shapes{k} = size (guess); counts(k) = numel (guess);
    if (cached), sources{k} = model.runtime_info.sources{id};
    else sources{k} = edges(edges(:, 2) == id, 1)'; endif
  endfor
  if (isfield (model,'simulink_controls') && all (counts == 1) ...
      && any (cellfun (@(value) numel (value) > 1, {model.blocks(ids).value})))
    % Algebraic loops need a shape at every port before fsolve can pack
    % the unknowns. Propagate shapes from known external signals and matrix
    % gains. Never execute arbitrary user functions to infer dimensions.
    known = current;
    known(ids) = {[]};
    for pass = 1:numel (ids)
      changed = false;
      for j = 1:numel (ids)
        id = ids(j); block = model.blocks(id);
        if (! isempty (known{id})), continue; endif
        inputs = known(sources{j});
        available = inputs(! cellfun (@isempty, inputs));
        if (strcmp (block.type,'Gain') && ! isscalar (block.value) && columns (block.value) > 1 ...
            && isempty (available))
          % The Matrix(K*u) (u vector) adapter has a vec input.
          source = model.blocks(sources{j}(1));
          if (strcmp (source.type,'Function') && strcmp (source.name,'vec'))
            known{id} = zeros (rows (block.value), 1);
          endif
        elseif (! isempty (available))
          switch (block.type)
            case {'Inport','Outport','Scope','Saturation'}
              known{id} = zeros (size (available{1}));
            case 'Gain'
              known{id} = zeros (size (block.value * available{1}));
            case 'Sum'
              if (numel (available) == 2)
                known{id} = zeros (size (available{1} + available{2}));
              elseif (! isscalar (available{1}))
                known{id} = zeros (size (available{1}));
              endif
            case 'Function'
              if (strcmp (block.name,'vec')), known{id} = zeros (numel (available{1}), 1); endif
          endswitch
        endif
        changed |= ! isempty (known{id});
      endfor
      if (! changed), break; endif
    endfor
    for j = 1:numel (ids)
      id = ids(j);
      if (numel (known{id}) > 1)
        states{id} = known{id};
        shapes{j} = size (known{id}); counts(j) = numel (known{id});
      endif
    endfor
  endif
  offsets = [0 cumsum(counts)];
  initial = zeros (offsets(end), 1);
  for k = 1:numel(ids), initial(offsets(k)+(1:counts(k))) = states{ids(k)}(:); endfor
  settings = optimset ('TolX', 1e-12, 'TolFun', 1e-12, 'MaxIter', 100, ...
      'MaxFunEvals', max (200, 100 * (numel(initial) + 1)), ...
      'Updating', 'on', 'AutoScaling', 'off', 'Jacobian', 'off');
  % Broyden updates can stall even at a tiny residual (e.g. x=x^2 near zero).
  % Retry from the original guess with the checked Jacobian, never accepting
  % a failed solver status or relaxing the residual/conditioning contract.
  attempts = {settings,optimset(settings,'Updating','off','Jacobian','on')};
  for attempt = 1:numel(attempts)
    try
      [solution, unused, status] = fsolve (@residual, initial, attempts{attempt});
      if (isfield (model,'simulink_controls'))
        % A converged solution can exceed a hard bound by a few ulps.
        % Project onto the feasible interval before the independent
        % residual and Jacobian checks, never after accepting the state.
        for j = 1:numel (ids)
          block = model.blocks(ids(j));
          if (strcmp (block.type,'Saturation') && numel (block.value) == 2)
            range = offsets(j) + (1:counts(j));
            solution(range) = min (block.value(2), max (block.value(1), solution(range)));
          endif
        endfor
      endif
      % Fresh independent acceptance checks also run after library-managed
      % finite differences and approximate Broyden updates.
      [error_value, jacobian] = residual (solution);
      maximum = max (abs (error_value));
      if (status <= 0 || !isfinite(maximum) || maximum > 1e-9)
        error ('ob_run:AlgebraicConvergence', 'failed to converge (status %d, maximum residual %.6g)',status,maximum);
      endif
      % Refine linear vector loops once with the checked Jacobian. Keep
      % the original solution unless the simultaneous residual decreases.
      if (maximum > 0 && isfield (model, 'simulink_controls') && any (counts > 1))
        types = {model.blocks(ids).type};
        functions = ids(strcmp (types, 'Function'));
        if (all (ismember (types, {'Inport', 'Outport', 'Gain', 'Sum', 'Function'})) ...
            && all (strcmp ({model.blocks(functions).name}, 'vec')))
          refined = solution - jacobian \ error_value;
          if (all (isfinite (refined)) && norm (evaluate (refined), Inf) < maximum)
            solution = refined;
          endif
        endif
      endif
      break;
    catch err
      if (attempt == numel (attempts) || ! any (strcmp (err.identifier, ...
          {'ob_run:AlgebraicConvergence', 'ob_run:AlgebraicJacobian'})))
        identifier = err.identifier;
        if (isempty (identifier)), identifier = 'ob_run:AlgebraicEvaluation'; endif
        error (identifier, 'ob_run: algebraic loop [%s] at time %.17g: %s', ...
               loop_description(model,ids), time, err.message);
      endif
    end_try_catch
  endfor
  for k = 1:numel (ids)
    accepted = reshape (solution(offsets(k) + (1:counts(k))), shapes{k});
    current{ids(k)} = states{ids(k)} = accepted;
  endfor

  function [constraint, jacobian] = residual (candidate)
    constraint = evaluate (candidate);
    if (nargout < 2), return; endif
    jacobian = zeros (numel(candidate));
    for column = 1:numel (candidate)
      perturbed = candidate;
      increment = sqrt (eps) * max (1, abs (candidate(column)));
      perturbed(column) += increment;
      jacobian(:, column) = (evaluate (perturbed) - constraint) / increment;
    endfor
    if (any (! isfinite (jacobian(:))) || rcond (jacobian) <= eps)
      error ('ob_run:AlgebraicJacobian', 'singular algebraic Jacobian; rescale the equations or supply another algebraic_initial');
    endif
  endfunction

  function evaluated = evaluate (candidate)
    values = current;
    for j = 1:numel (ids)
      values{ids(j)} = reshape (candidate(offsets(j) + (1:counts(j))), shapes{j});
    endfor
    evaluated = zeros (numel (candidate), 1);
    for j = 1:numel (ids)
      id = ids(j);
      output = ob_direct_output (model.blocks(id), values(sources{j}), id);
      if (! isa (output, 'double') || ! isreal (output) || issparse (output) ...
          || isempty (output) || any (! isfinite (output(:))))
        error ('block %d output must be a nonempty finite real full double matrix', id);
      endif
      if (! isequal (size (output), shapes{j}))
        error ('block %d output shape must match algebraic_initial (default scalar zero)', id);
      endif
      range = offsets(j) + (1:counts(j));
      evaluated(range) = candidate(range) - output(:);
    endfor
  endfunction
endfunction

function description = loop_description (model, ids)
  labels = cell (1, numel (ids));
  for k = 1:numel (ids)
    label = sprintf ('%d/', model.algebraic_paths{ids(k)});
    labels{k} = label(1:end-1);
  endfor
  description = strjoin (labels, ' ');
endfunction
