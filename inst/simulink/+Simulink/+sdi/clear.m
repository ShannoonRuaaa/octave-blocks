function clear ()
  % CLEAR  Clear all runs and signals from the Simulink.sdi session store.
  Simulink.sdi.sdi_store ('clear');
endfunction
