function [links, looped] = ob_feedback_links (flat)
  % LINKS = OB_FEEDBACK_LINKS (FLAT) lists the edges of the compiled model
  % FLAT that enter a conditional subsystem from its own dependency cycle.
  % LOOPED lists every block that lies on a dependency cycle.
  edges = ob_edges (flat);
  types = {flat.blocks.type};
  n = numel (types);
  delayed = ismember (types, {'Unit Delay', 'Discrete Integrator', 'Integrator', 'Transport Delay', 'Limited Integrator'});
  direct = edges(! delayed(edges(:,3)),:);
  graph = sparse (direct(:,1), direct(:,3), true, n, n) | speye (n);
  [order, ~, bounds] = dmperm (graph);
  member = zeros (1, n);
  for k = 1:numel (bounds) - 1, member(order(bounds(k):bounds(k+1)-1)) = k; endfor
  direct = direct(member(direct(:,1)) == member(direct(:,3)),:);
  looped = unique (direct(:,[1 3])(:))';
  links = direct(strcmp (types(direct(:,3)), 'Conditional Subsystem'),:);
endfunction
