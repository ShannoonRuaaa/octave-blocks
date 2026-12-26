function ports = ob_continuous_input_ports (model, edges, sampled)
  % A root table contributes solver boundaries if any outgoing path
  % bypasses an explicit sampler. Edges are [source destination].
  sources = unique (edges(! sampled(edges(:,2)),1));
  blocks = model.blocks(sources);
  external = strcmp ({blocks.type}, 'External Input');
  ports = unique ([blocks(external).value]);
endfunction
