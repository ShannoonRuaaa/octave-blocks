function model = ob_subsystem_template ()
  ## -*- texinfo -*-
  ## @deftypefn {} {@var{model} =} ob_subsystem_template ()
  ## Return a virtual subsystem model with Inport, unit Gain and Outport.
  ## The ports are numbered 1.  Edit the returned model struct and assign
  ## it to a Subsystem block's value to embed it in another diagram.
  ##
  ## Inputs:
  ##
  ## None.
  ##
  ## Outputs:
  ##
  ## @table @var
  ## @item model
  ## Model struct with blocks 1 Inport (port 1), 2 Gain (value 1) and
  ## 3 Outport (port 1), wired in that order.
  ## @end table
  ##
  ## Example:
  ##
  ## @example
  ## child = ob_subsystem_template ();
  ## child.blocks(2).value = 2;
  ## m = ob_example ();
  ## m.blocks(2).type = "Subsystem";
  ## m.blocks(2).value = child;
  ## r = ob_run (m, 0:0.1:1);
  ## @end example
  ## @seealso{ob_model_at, ob_subsystem_example}
  ## @end deftypefn

  model = ob_example ();
  model.blocks(1).type = "Inport"; model.blocks(1).value = 1; model.blocks(1).name = "In1";
  model.blocks(2).value = 1;
  model.blocks(3).type = "Outport"; model.blocks(3).value = 1; model.blocks(3).name = "Out1";
endfunction
