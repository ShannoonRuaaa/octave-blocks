function ma = modeladvisor (sys)
  % MODELADVISOR  Open or return a headless Simulink.ModelAdvisor instance.
  ma = Simulink.ModelAdvisor.getModelAdvisor (sys);
endfunction
