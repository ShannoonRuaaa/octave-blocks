function [body, hit] = ob_reset_hits (body, u, mode, rate, rule)
% OB_RESET_HITS  Add the blocks that detect resets in a sampled signal.
%   [BODY, HIT] = OB_RESET_HITS (BODY, U, MODE, RATE, RULE) appends to
%   the builder model BODY (see ob_builder_block) the blocks that read the
%   output of block U at the hits of RATE. Block HIT is 1 at a reset and 0
%   otherwise. MODE is 'rising', 'falling', 'either' or 'level'; a level
%   also resets at the hit at which the signal returns to zero.
%
%   Simulink has two rules for a signal that passes through zero. With RULE
%   'sign', used by discrete integrators, only a change between positive and
%   not positive counts. With 'edge', used by delays and subsystems, leaving
%   and reaching zero count too, except that two hits in a row cannot both
%   be edges in the same direction, and the first hit has no edge.

  clocked = [];
  if (strcmp (rule, 'sign') || strcmp (mode, 'level'))
    comparison = '>';
    if (strcmp (mode, 'level')), comparison = '~='; endif
    [body, active] = ob_builder_block (body, 'Subsystem', ob_compare_to_zero (comparison), 'Active', .25, .92, u);
    [body, clocked] = ob_builder_block (body, 'Unit Delay', 0, 'Previous reset', .4, .92, active);
    switch (mode)
      case 'rising', detector = ob_relational_operator ('>');
      case 'falling', detector = ob_relational_operator ('<');
      case 'either', detector = ob_relational_operator ('~=');
      case 'level', detector = ob_logical_operator ('OR', 2);
    endswitch
    [body, hit] = ob_builder_block (body, 'Subsystem', detector, 'Reset now', .55, .92, [active clocked]);
  else
    smallest = 2^-1074;
    [body, one] = ob_builder_block (body, 'Constant', 1, 'One', .1, .2);
    [body, zero] = ob_builder_block (body, 'Constant', 0, 'Zero', .1, .1);
    [body, minus] = ob_builder_block (body, 'Gain', -1, 'Negated', .2, .6, u);
    [body, sign(1)] = ob_builder_block (body, 'Switch', smallest, 'Positive', .3, .4, [one u zero]);
    [body, sign(2)] = ob_builder_block (body, 'Switch', smallest, 'Negative', .3, .6, [one minus zero]);
    for k = 1:2, [body, before(k)] = ob_builder_block (body, 'Unit Delay', 0, 'Previous', .4, .5, sign(k)); endfor
    [body, seen] = ob_builder_block (body, 'Unit Delay', 0, 'Seen', .4, .2, one);
    [body, sum1] = ob_builder_block (body, 'Sum', [], 'Nonzero before', .5, .5, before);
    [body, was_zero] = complement (body, one, sum1);
    % Edge 1 rises, edge 2 falls.
    for k = 1:2
      [body, left] = complement (body, one, sign(3-k));
      [body, from] = ob_builder_block (body, 'Product', [], 'From sign', .6, .4, [before(3-k) left]);
      [body, zero_edge] = ob_builder_block (body, 'Product', [], 'From zero', .6, .6, [was_zero sign(k)]);
      [body, edge] = ob_builder_block (body, 'Sum', [], 'Edge', .7, .5, [from zero_edge]);
      [body, edge] = ob_builder_block (body, 'Product', [], 'After first', .7, .4, [edge seen]);
      [body, last] = ob_builder_block (body, 'Unit Delay', 0, 'Last edge', .7, .3, edge);
      [body, fresh] = complement (body, one, last);
      [body, active(k)] = ob_builder_block (body, 'Product', [], 'New edge', .8, .5, [edge fresh]);
      clocked(end+1) = last;
    endfor
    hit = active(1);
    if (strcmp (mode, 'falling')), hit = active(2);
    elseif (strcmp (mode, 'either')), [body, hit] = ob_builder_block (body, 'Sum', [], 'Any edge', .85, .5, active); endif
    clocked = [clocked before seen];
  endif
  if (! isfield (body, 'sample_times')), body.sample_times = zeros (0, 2); endif
  body.sample_times(end+1:numel (body.blocks),:) = 0;
  body.sample_times(clocked,:) = repmat (rate, numel (clocked), 1);
endfunction

function [body, id] = complement (body, one, source)
  [body, negative] = ob_builder_block (body, 'Gain', -1, 'Negated', .5, .3, source);
  [body, id] = ob_builder_block (body, 'Sum', [], 'Complement', .5, .3, [one negative]);
endfunction
