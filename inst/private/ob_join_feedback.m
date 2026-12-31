function model = ob_join_feedback (model)
  % MODEL = OB_JOIN_FEEDBACK (MODEL) removes the hidden blocks that
  % ob_split_feedback added to this diagram and restores its wires. The
  % blocks are recognized by their metadata at any position.
  if (! isfield (model.blocks, 'simulink')), return; endif
  added = cellfun (@(meta) isstruct (meta) && isfield (meta, 'FeedbackOf'), {model.blocks.simulink});
  if (! any (added)), return; endif
  marks = zeros (1, numel (added));
  for id = find (! added)
    meta = model.blocks(id).simulink;
    if (isstruct (meta) && isfield (meta, 'FeedbackUnit'))
      marks(id) = meta.FeedbackUnit;
      model.blocks(id).simulink = rmfield (meta, 'FeedbackUnit');
    endif
  endfor
  edges = ob_edges (model);
  for id = find (added)
    meta = model.blocks(id).simulink;
    if (isempty (meta.FeedbackOf)), continue; endif
    original = find (marks == meta.FeedbackOf, 1);
    if (isempty (original)), continue; endif
    moved = edges(:,1) == id;
    edges(moved,1) = original; edges(moved,2) = meta.FeedbackPort;
  endfor
  edges = edges(! added(edges(:,1))' & ! added(edges(:,3))',:);
  position = cumsum (! added);
  edges(:,[1 3]) = reshape (position(edges(:,[1 3])), [], 2);
  model.edges = edges;
  model.blocks = model.blocks(! added);
  if (isfield (model, 'sample_times') && rows (model.sample_times) == numel (added))
    model.sample_times = model.sample_times(! added,:);
  endif
endfunction
