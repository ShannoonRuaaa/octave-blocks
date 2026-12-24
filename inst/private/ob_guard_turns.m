function turns = ob_guard_turns (blocks, sources, steps, slots, guards, t, h, x, dense)
  % Ascending powers of the normalized step coordinate z in [0,1].
  % Critical points partition a polynomial into monotone intervals.
  % They are probes only. The runtime checks the actual control signs.
  turns = [];
  p = cell (size (slots));
  for id = steps(:)'
    src = sources{id};
    switch blocks(id).type
      case 'Time'
        a = [t h];
      case 'Integrator'
        row = slots(id);
        a = [x(row) dense(row,:)];
      case 'Constant'
        a = double (blocks(id).value);
      case {'Inport','Outport'}
        a = p{src};
      case 'Gain'
        a = double (blocks(id).value) * p{src};
      case 'Sum'
        a = p{src(1)}; b = p{src(2)};
        if (numel (a) < numel (b)), a(end+1:numel(b)) = 0; endif
        a(1:numel(b)) += b;
      case {'Product','Function'}
        a = conv (p{src(1)},p{src(2)});
    endswitch
    % Bound polynomial growth under repeated squaring. Unsupported
    % expressions retain the endpoint sign check.
    if (isempty (a) || numel (a) > 33 || any (! isfinite (a))), return; endif
    p{id} = a;
  endfor
  for id = guards
    a = p{id};
    if (numel (a) < 3), continue; endif
    % Normalize before differentiating to keep large but finite controls
    % in range. Roundoff in high powers can otherwise dominate the
    % companion matrix even though z never exceeds one.
    scale = max (abs (a(2:end)));
    if (scale == 0), continue; endif
    slope = (1:numel(a)-1) .* (a(2:end)/scale);
    % Skip the eigenvalue solve if the derivative cannot change sign.
    if (abs (slope(1)) >= sum (abs (slope(2:end)))), continue; endif
    last = find (abs (slope) > eps (max (abs (slope))), 1, 'last');
    z = roots (slope(last:-1:1));
    z = real (z(imag (z) == 0));
    turns = [turns; z(z > 0 & z < 1)];
  endfor
  turns = unique (turns(:))';
endfunction
