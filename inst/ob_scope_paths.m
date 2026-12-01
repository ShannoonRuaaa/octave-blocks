function paths = ob_scope_paths (model, prefix = [])
  ## -*- texinfo -*-
  ## @deftypefn {} {@var{paths} =} ob_scope_paths (@var{model}, @var{prefix})
  ## Return a cell row of paths to every Scope in a model hierarchy.
  ## Each path is a row of block indices from the root to a Scope.  The
  ## optional @var{prefix}, normally empty, is prepended to every path.
  ## Scopes are visited in block order, descending into each Subsystem.
  ##
  ## Inputs:
  ##
  ## @table @var
  ## @item model
  ## Octave Blocks model struct.
  ## @item prefix
  ## Row of block indices prepended to every path (default @code{[]}).
  ## @end table
  ##
  ## Outputs:
  ##
  ## @table @var
  ## @item paths
  ## Cell row; each element is a row of block indices from the root to one
  ## Scope, usable with @code{ob_scope_data}.
  ## @end table
  ##
  ## Example:
  ##
  ## @example
  ## m = ob_oscillator ();
  ## paths = ob_scope_paths (m);
  ## r = ob_run (m, 0:0.1:10);
  ## traces = ob_scope_data (r, paths@{1@});
  ## @end example
  ## @seealso{ob_scope_data, ob_signal_values}
  ## @end deftypefn

  paths = {};
  for id = 1:numel (model.blocks)
    if (strcmp (model.blocks(id).type, 'Scope'))
      paths{end + 1} = [prefix id];
    elseif (strcmp (model.blocks(id).type, 'Subsystem'))
      paths = [paths ob_scope_paths(model.blocks(id).value, [prefix id])];
    endif
  endfor
endfunction
