# Simulink API & Environment Compatibility Roadmap

**Planning baseline** — 1.1.0, before the experimental command extensions.
The tables below describe the original proposal. See the [command guide](SIMULINK_API.md)
for implemented behavior and limitations. Performance targets are goals.
**Target:** Phased compatibility plan covering every deduplicated symbol across Simulink Environment Fundamentals, Modeling, Architecture, Design Data, Analysis/Transformation, and Simulation I/O, while preserving `octave-blocks` invariants (C99/engine/interpreter parity, `<= 2.0x` MATLAB runtime on compiled simulation workloads, zero breaking changes within `1.x`).

---

## Status Legend

- **Implemented**: Available today in `inst/ob_simulink.m` or core `ob_*` functions.
- **Foundation Ready**: Core algorithmic engine exists (`ob_linearize`, `ob_findop`, `ob_c2d_state_space`, `ob_input_signal`, `ob_accelerate`) and needs the Simulink-named wrapper/object API.
- **Planned (Full)**: Pure-Octave / C99 implementation planned for the listed milestone.
- **Planned (Headless / Shim)**: MATLAB-desktop-specific UI, toolstrip, or proprietary binary format; implemented as an Octave GUI equivalent, open-format counterpart, or explicit headless compatibility shim with identified diagnostics.

---

## Baseline Inventory (Already Implemented in `1.1.0`)

| Area | Implemented Today (`ob_simulink` / Core) |
| --- | --- |
| Programmatic Editing | `new_system`, `load_system`, `open_system`, `save_system`, `close_system`, `bdclose`, `bdIsLoaded`, `add_block`, `delete_block`, `add_line`, `delete_line`, `get_param`, `set_param`, `find_system`, `sim` |
| Analysis & Linearization | `linmod` (via `ob_simulink` / `ob_linearize`), `ob_findop` (`findop`/`trim` engine), `ob_c2d_state_space` (discretization engine) |
| Simulation Data | `ob_simulink('dataset', ...)` / `ob_input_signal` (`Simulink.SimulationData.Dataset` foundation) |
| Language Builtins | `struct` (native GNU Octave builtin) |

---

## Phase 1 — `v1.3.0`: Programmatic Model Editing, Introspection & Session State

**Goal:** Make programmatic model-building scripts from MATLAB/Simulink run with minimal or zero edits in GNU Octave.

### 1.1 Session & Diagram State (16 symbols)
- **Session lifecycle:** `start_simulink`, `isSimulinkStarted`, `simulink`, `Simulink.allBlockDiagrams`, `slCharacterEncoding`, `slIsFileChangedOnDisk`
- **Active context:** `bdroot`, `bdIsDirty`, `bdIsLibrary`, `bdIsSubsystem`, `gcs`, `gcb`, `gcbh`, `gcbp`, `getfullname`, `getSimulinkBlockHandle`
- **Architecture note:** Extend the in-memory registry in `inst/ob_simulink.m` to track per-model dirty flags, diagram type (`model` | `library` | `subsystem`), disk modification timestamps, and current block/system cursors.

### 1.2 Graph Editing, Querying & Annotations (17 symbols)
- **Editing:** `replace_block`, `add_param`, `delete_param`, `addterms`, `Simulink.connectBlocks`
- **Subsystem refactoring:** `Simulink.BlockDiagram.createSubsystem`, `Simulink.BlockDiagram.expandSubsystem`, `Simulink.BlockDiagram.copyContentsToSubsystem`, `Simulink.BlockDiagram.deleteContents`, `Simulink.SubSystem.copyContentsToBlockDiagram`, `Simulink.SubSystem.deleteContents`
- **Structured search:** `Simulink.FindOptions`, `Simulink.findBlocks`, `Simulink.findBlocksOfType`
- **Annotations & documentation:** `Simulink.Annotation`, `getCallbackAnnotation`, `getCurrentAnnotation`, `docblock`

### 1.3 Auto-Layout, Metadata, Templates & Export (18 symbols)
- **Layout & visual highlighting:** `Simulink.BlockDiagram.arrangeSystem`, `Simulink.BlockDiagram.routeLine`, `Simulink.BlockDiagram.resizeBlocksToFitContent`, `hilite_system`, `highlight`, `removehighlight`, `orient`, `print`, `simulinkScreenshot`
- **Model metadata & templates:** `Simulink.MDLInfo`, `Simulink.MDLInfo.getDescription`, `Simulink.MDLInfo.getMetadata`, `Simulink.createFromTemplate`, `Simulink.defaultModelTemplate`, `Simulink.exportToTemplate`, `Simulink.exportToVersion`, `Simulink.findTemplates`, `Simulink.removeStaleModelViewStates`
- **Acceptance criteria:** Top-level convenience shims (e.g. `inst/+Simulink/` package namespace) + unit tests matching Simulink return types and edge/port renumbering invariants.

---

## Phase 2 — `v1.4.0`: Configuration Sets, Sample Times & Simulation I/O

**Goal:** Full programmatic configuration management, sample-time/schedule introspection, and `Dataset`-based simulation input/output pipelines.

### 2.1 Configuration Sets & References (20 symbols)
- **Objects:** `Simulink.ConfigSet`, `Simulink.ConfigSetRef`
- **Attachment & activation:** `attachConfigSet`, `attachConfigSetCopy`, `detachConfigSet`, `getActiveConfigSet`, `getConfigSet`, `getConfigSets`, `getRefConfigSet`, `setActiveConfigSet`
- **Persistence & propagation:** `Simulink.BlockDiagram.loadActiveConfigSet`, `Simulink.BlockDiagram.saveActiveConfigSet`, `Simulink.BlockDiagram.propagateConfigSet`, `Simulink.BlockDiagram.restoreConfigSet`
- **Reference overrides (`configset.reference.*`):** `getOverriddenParameters`, `hasOverriddenParameters`, `isParameterOverridden`, `overrideParameter`, `restoreAllOverriddenParameters`, `restoreOverriddenParameter`

### 2.2 Sample Times, Execution Order & Scheduling (15 symbols)
- **Sample-time inspection:** `Simulink.SampleTime`, `Simulink.BlockPortData`, `Simulink.Block.getSampleTimes`, `Simulink.BlockDiagram.getSampleTimes`, `Simulink.BlockDiagram.getExecutionOrder`, `Simulink.getOutportInheritsInitialValue`
- **Explicit scheduling & events:** `simulink.schedule.createSchedule`, `simulink.schedule.OrderedSchedule`, `simulink.event.InputWrite`, `simulink.event.InputWriteLost`, `simulink.event.InputWriteTimeout`
- **Sample-time palettes (`simulink.sampletimecolors.*`):** `Palette`, `applyPalette`, `getPalette`, `removePalette`, `storePalette`
- **Architecture note:** Directly expose `ob_compile_model`'s topological `order` and `rates` table without duplicating solver logic.

### 2.3 Simulation Input/Output, Datasets & Signal Builders (26 symbols)
- **SimulationData objects:** `Simulink.SimulationData.Dataset`, `Simulink.SimulationData.DatasetRef`, `Simulink.SimulationData.BlockPath`, `Simulink.SimulationData.DataStoreMemory`, `Simulink.SimulationData.createStructOfTimeseries`
- **Root Inport mapping & conversion:** `convertToSLDataset`, `createInputDataset`, `getInputString`, `getRootInportMap`, `getSlRootInportMap`, `mapDataToInport`, `loadScenarioToWorkspace`, `getSupportedFileTypes`, `matlab.io.datastore.SimulationDatastore`
- **I/O readers & adapters (`Simulink.io.*`):** `BaseWorkspace`, `ModelWorkspace`, `MatFile`, `FileType`, `MDF`, `SLDVMatFile`, `SignalBuilderSpreadsheet`, `PluggableNamespace`, `getFileTypeDiagnostics`
- **Playback & Signal Builder:** `Simulink.playback.Signal`, `Simulink.playback.createSignals`, `signalbuilder`, `signalBuilderToSignalEditor`

---

## Phase 3 — `v1.5.0`: Design Data, Dictionaries, Buses, Types & Lookup Objects

**Goal:** Support Simulink's data-driven modeling layer—parameters, data dictionaries, structured buses, fixed-point/enum data types, and lookup-table objects—while keeping compiled C99 execution fast (`<= 2.0x` MATLAB).

### 3.1 Parameters, Signals & Workspaces (11 symbols)
- **Objects:** `Simulink.Parameter`, `Simulink.DualScaledParameter`, `Simulink.Signal`, `Simulink.CoderInfo`, `Simulink.ModelWorkspace`, `Simulink.WorkspaceVar`, `Simulink.VariableUsage`
- **Resolution & export:** `Simulink.findVars`, `slexpr`, `tunablevars2parameterobjects`, `disableimplicitsignalresolution`, `matlab.io.saveVariablesToScript`

### 3.2 Data Dictionaries & External Data Sources (25 symbols)
- **Core dictionary API:** `Simulink.data.Dictionary`, `Simulink.data.DataConnection`, `Simulink.data.DataSourceWorkspace`, `Simulink.data.connect`
- **Dictionary lifecycle (`Simulink.data.dictionary.*`):** `create`, `open`, `closeAll`, `getOpenDictionaryPaths`, `Section`, `Entry`, `EnumTypeDefinition`
- **Global workspace bridge (`Simulink.data.*`):** `assigninGlobal`, `evalinGlobal`, `existsInGlobal`, `getVariableFromGlobal`, `resolveInGlobal`
- **Data source & adapter framework:** `Simulink.data.dataSource.{addSource, getSourceNames, hasSource, removeSource}`, `Simulink.data.adapters.{AdapterDataTester, BaseMatlabFileAdapter, catalog, registerAdapter, unregisterAdapter}`, `Simulink.LibraryDictionary.{clear, refresh, resetLibraryLinks}`
- **Storage format:** Open JSON/SQLite `.obdd` backing store with `.sldd` import/export bridge where feasible.

### 3.3 Composite Interfaces (Buses) & Data Stores (15 symbols)
- **Bus objects & helpers:** `Simulink.Bus`, `Simulink.BusElement`, `Simulink.Bus.addElementToPort`, `Simulink.Bus.cellToObject`, `Simulink.Bus.createMATLABStruct`, `Simulink.Bus.createObject`, `Simulink.Bus.objectToCell`, `Simulink.Bus.save`
- **Bus port utilities:** `Simulink.BlockDiagram.addBusToVector`, `createBusPort`, `getLeafBusElements`, `getNumLeafBusElements`, `renameElementOfPort`, `simplifyInterfacesWithBusPorts`
- **Data stores:** `Simulink.DataStore` (backed by flattened shared state channels in `ob_codegen` / `ob_accelerate`)

### 3.4 Data Types, Enumerations, Fixed-Point & Units (21 symbols)
- **Type objects:** `Simulink.AliasType`, `Simulink.NumericType`, `Simulink.ValueType`, `Simulink.DateTimeType`, `Simulink.IntEnumType`, `Simulink.Block.getInternalDataType`, `stringtype`
- **Enum management:** `enumeration`, `Simulink.defineIntEnumType`, `Simulink.findIntEnumType`, `Simulink.clearIntEnumType`, `Simulink.data.getEnumTypeInfo`, `Simulink.data.isSupportedEnumClass`, `Simulink.data.isSupportedEnumObject`, `Simulink.importExternalCTypes`
- **Fixed-point & type tables:** `fixdt`, `fixptbestexp`, `fixptbestprec`, `showblockdatatypetable`
- **Units:** `showunitslist`, `createCustomDBFromExcel`, `rehashUnitDBs`

### 3.5 Lookup Table & Architectural Data Objects (23 symbols)
- **Lookup tables:** `Simulink.Breakpoint`, `Simulink.LookupTable`, `Simulink.lookuptable.{Breakpoint, Evenspacing, StructTypeInfo, Table}` (lowered directly to native `ob_prelookup` / `ob_interpolation_prelookup` C99 tables)
- **Architectural data (`Simulink.dictionary.*`):** `ArchitecturalData`, `archdata.{create, open, AliasType, Constant, DataElement, DataInterface, EnumType, Enumeral, FunctionArgument, FunctionElement, NumericType, PhysicalElement, PhysicalInterface, ServiceInterface, StructElement, StructType, ValueType}`

---

## Phase 4 — `v1.6.0`: Modular Architecture — Variants, Model/Subsystem References & Libraries

**Goal:** Enable large-scale multi-file and multi-configuration Simulink projects.

### 4.1 Variant Systems (6 symbols)
- `Simulink.VariantControl`, `Simulink.VariantExpression`, `Simulink.VariantUtils`, `Simulink.VariantVariable`, `Simulink.VariantBank`, `Simulink.VariantBankCoderInfo`
- **Architecture note:** Resolve active variant choices at `ob_compile_model` time (eliminating inactive branches before C99 codegen so there is zero runtime overhead).

### 4.2 Libraries, Model References & Build Cache (14 symbols)
- **Libraries & dependency graph:** `libinfo`, `find_mdlrefs`, `pathsToReferencedModel`, `depview`, `Simulink.BlockPath`
- **Model reference workflow:** `Simulink.BlockDiagram.refreshBlocks`, `Simulink.ModelReference.refresh`, `Simulink.SubSystem.convertToModelReference`, `Simulink.fileGenControl`, `createExternalParametersAlternateSource`
- **Build & cache artifacts:** `slbuild`, `slxcinfo`, `slxcmerge`, `slxcunpack` (mapped to `ob_accelerate` / `ob_codegen` C99 build cache)

### 4.3 Subsystem References (16 symbols)
- **Conversion:** `Simulink.SubsystemReference.convertSubsystemToSubsystemReference`, `convertSubsystemReferenceBlockToSubsystem`, `convertAllSubsystemReferenceBlocksToSubsystem`
- **Instance & lock queries:** `getActiveInstances`, `getAllInstances`, `getAllDirtyInstances`, `getAllReferencedSubsystemBlockDiagrams`, `getNearestParentSubsystemReferenceBlock`, `getSystemOwningTheLock`, `isSystemLocked`
- **Signatures & test hooks:** `generateSignatures`, `removeSignatures`, `getUnitTestNames`, `setCodegenPath`, `showSignatureDiffDialogForSS`, `showSignatureDiffDialogForUnitTests`

### 4.4 Protected Models (7 symbols — Open `.obxp` Counterpart + Shim)
- `Simulink.ModelReference.protect`, `Simulink.ProtectedModel.{createHarness, getPublisher, verifySignature, suppressSignatureVerification}`, `slxpinfo`, `unpackPublishedModelDataSources`, `unpackPublishedModelSupplementalFiles`
- **Scope note:** MathWorks `.slxp` encryption is proprietary; `octave-blocks` will support compiling a model into a sealed binary MEX + manifest archive (`.obxp`) with SHA-256 signature verification and harness generation, while returning an explicit `octave_blocks:ProprietaryFormatUnsupported` error on encrypted MathWorks `.slxp` files.

---

## Phase 5 — `v1.7.0`: Analysis, Model Transformation, Diagnostics & Search

**Goal:** Complete control-design analysis (`linmod`/`findop`/`linearize`/`sldiscmdl`), diagnostics, signal tracing, and workspace model indexing.

### 5.1 Trimming, Linearization & Discretization (10 symbols — Foundation Ready)
- **Linearization:** `linmod`, `linmod2`, `linmodv5`, `dlinmod`, `linearize`, `slLinearizer` (built on `inst/ob_linearize.m` + central-difference / complex-step Jacobians on the C99 engine)
- **Operating point search:** `trim`, `findop` (built on `inst/ob_findop.m`)
- **Discretization:** `sldiscmdl`, `slmdldiscui` (built on `inst/ob_c2d_state_space.m` + Tustin/ZOH/FOH block transforms)

### 5.2 Diagnostics, Tracing & Model Advisor (12 symbols)
- **Diagnostics:** `sldiagnostics`, `Simulink.SuppressedDiagnostic`, `Simulink.suppressDiagnostic`, `Simulink.restoreDiagnostic`, `Simulink.getSuppressedDiagnostics`, `edittime.getDisplayIssues`, `edittime.setDisplayIssues`
- **Signal tracing:** `sltrace`, `sltrace.Graph` (built on `ob_compile_model` directed dependency graph)
- **Static checks:** `Simulink.ModelAdvisor`, `ModelAdvisor.Preferences`, `modeladvisor` (extensible rule runner checking algebraic loops, unconnected ports, sample-time mismatches, and C99 acceleration compatibility)

### 5.3 Model Finder & Indexing (9 symbols)
- `ModelFinderFilter`, `modelfinder`, `modelfinder.{createDatabase, deleteDatabase, importDatabase, registerFolder, unregisterFolder, searchFilter, setDatabaseForSearch, setDatabaseToIndex}` (backed by a lightweight local SQLite/JSON index of `.obm` / `.slx` metadata)

---

## Phase 6 — `v2.0.0`: Multicore Targets, Environment Customization & External Bridges

**Goal:** Multicore scheduling abstractions and graceful Octave GUI / headless compatibility for MATLAB-desktop-only APIs.

### 6.1 Multicore Processor Targets (10 symbols)
- `Simulink.GlobalDataTransfer`, `Simulink.architecture.{add, config, delete, find_system, get_param, importAndSelect, profile, register, set_param}`
- **Architecture note:** Partition independent subgraphs into OpenMP / pthreads tasks in `ob_codegen` with explicit double-buffered `GlobalDataTransfer` channels.

### 6.2 Environment Customization, Toolstrip & Library Browser (28 symbols — Octave GUI / Headless Shims)
- **Library browser & history:** `slLibraryBrowser`, `LibraryBrowser.LBStandalone`, `LibraryBrowser.LibraryBrowser2`, `Simulink.history.clear`, `frameedit`
- **Toolstrip & menu customization:** `slConvertCustomContextMenus`, `slConvertCustomMenus`, `slCreateToolstripComponent`, `slCreateToolstripTab`, `slDestroyToolstripComponent`, `slEditToolstripAction`, `slEditToolstripCommand`, `slEditToolstripIcon`, `slEditToolstripWidget`, `slExportFavoriteCommands`, `slImportFavoriteCommands`, `slLoadedToolstripComponents`, `slPersistToolstripComponent`, `slReloadStudioConfig`, `slReloadToolstripConfig`, `slResetFavoriteCommands`, `slUIDeveloperMode`, `slUpdateToolstripComponent`, `slValidateContextMenu`, `sl_refresh_customizations`
- **Block search training (`slblocksearchdb.*`):** `trainfrommodel`, `trainfrommodelsindir`, `untrainall`, `untrainmodel`, `untrainmodelsindir`
- **Scope note:** Provide a persistent JSON customization registry so user scripts calling these APIs do not crash in Octave, while wiring applicable actions (favorites, library browser, block search ranking) into the Octave Blocks GUI.

### 6.3 External Proprietary Verification Bridges (3 symbols — Explicit Stubs)
- `polyspaceArtifact`, `polyspacePackNGo`, `pslinkoptions`
- **Scope note:** Polyspace is a separate commercial MathWorks product. Provide `pslinkoptions` option-container compatibility and a `polyspacePackNGo` C99 source-bundle exporter (compatible with `ob_codegen` output for external static analyzers such as `cppcheck` or `clang-tidy`).

---

## Engineering & Performance Gates (All Phases)

1. **Runtime Parity Gate:** Every simulation, linearization, and dataset-loading API that executes over time steps must remain **`<= 2.0x` MATLAB R2026b runtime** via `ob_accelerate` (`log_signals = 'scopes'` for output-only workloads).
2. **Namespace Layout:** Expose MATLAB-style dotted APIs via Octave `+Simulink/`, `+simulink/`, `+configset/`, `+edittime/`, `+modelfinder/`, `+ModelAdvisor/`, `+LibraryBrowser/`, `+slblocksearchdb/`, `+sltrace/`, and `+matlab/` packages alongside `ob_simulink` dispatch.
3. **No Silent Divergence:** Any proprietary binary format (`.slxp` encrypted models, Polyspace backends) or desktop-only UI hook must either map to a documented open Octave equivalent or raise an identified `octave_blocks:*` error.
4. **Verification per Milestone:** Each phase ships with paired Octave unit tests, `test_ob_error_identifiers()` compliance, updated `doc/SIMULINK_API.md` & `doc/COMPATIBILITY_GAPS.md`, and MATLAB R2026b parity/timing benchmarks where applicable.

---

## Part 2 — Simulation Execution, Run-Time Data, SDI, Debugging, Authoring & Integration (~340 Additional Symbols)

### Wave A — Core Simulation I/O, Run-Time Data & Acceleration
- **Simulation I/O & Execution:** `Simulink.SimulationInput` (`setBlockParameter`, `setModelParameter`, `setVariable`, `setExternalInput`, `setInitialState`, `setPreSimFcn`, `setPostSimFcn`, `setUserString`, `setUserData`, `applyToModel`, `loadVariablesFromMATFile`, `removeProperty`, `validate`, `showContents`), `Simulink.SimulationOutput` (`get`, `find`, `who`, `set`), `Simulink.SimulationMetadata`, `Simulink.Simulation.BlockParameter`, `Simulink.Simulation.Variable`
- **Multi-Simulation:** `parsim`, `batchsim`, `Simulink.Simulation.Future`, `Simulink.Simulation.Job`, `getSimulationJobs`
- **SimulationData Containers:** `Simulink.SimulationData.Dataset` (`addElement`, `getElement`, `find`, `removeElement`, `extractTimetable`), `Simulink.SimulationData.Signal`, `Simulink.SimulationData.State`, `Simulink.SimulationData.BlockPath`, `Simulink.SimulationData.Unit`, `Simulink.SimulationData.Parameter`, `Simulink.SimulationData.LoggingInfo`, `Simulink.SimulationData.ModelLoggingInfo` (`createFromModel`), `Simulink.SimulationData.SignalLoggingInfo`, `Simulink.SimulationData.createStructOfTimeseries`, `Simulink.SimulationData.forEachTimeseries`, `findSignal`, `getLogAsSpecifiedInModel`, `setLogAsSpecifiedInModel`, `verifySignalAndModelPaths`
- **Compilation, Loops, Initial State & Acceleration:** `Simulink.BlockDiagram.getAlgebraicLoops`, `Simulink.BlockDiagram.getInitialState`, `Simulink.BlockDiagram.getChecksum`, `Simulink.SubSystem.getChecksum`, `Simulink.getFileChecksum`, `Simulink.BlockDiagram.buildRapidAcceleratorTarget`, `slbuild`

### Wave B — Headless SDI, Signal Comparison & Diagnostics (`v1.3.0`)
- **SDI Run/Signal Store:** `Simulink.sdi.Run` (`create`, `getLatest`), `Simulink.sdi.Signal`, `createRun`, `addToRun`, `getAllRunIDs`, `getRun`, `getRunCount`, `getRunIDByIndex`, `getSignal`, `deleteRun`, `deleteSignal`, `copyRun`, `clear`, `isValidRunID`, `isValidSignalID`, `markSignalForStreaming`, `exportRun`, `save`, `load`, `plot`
- **Comparison & Metrics:** `Simulink.sdi.compareRuns`, `Simulink.sdi.compareSignals`, `Simulink.sdi.DiffRunResult` (`getLatest`), `Simulink.sdi.DiffSignalResult`, `Simulink.sdi.constraints.MatchesSignal` / `MatchesSignalOptions`, `Simulink.analytics.getMetrics`, signal stats (`min`, `max`, `mean`, `median`, `std`, `rms`, `bounds`)
- **Diagnostics:** `sldiagnostics`, `Simulink.suppressDiagnostic`, `Simulink.restoreDiagnostic`, `Simulink.getSuppressedDiagnostics`, `Simulink.SuppressedDiagnostic`, `sldiagviewer.{createStage, reportError, reportWarning, reportInfo, diary, DiagnosticReceiver, reportSimulationMetadataDiagnostics, Comparator.*}`

### Wave C — Design Studies, Steppable Sim, Masks & `coder.*` Shims (`v1.4.0`)
- **Design Studies:** `simulink.multisim.{DesignStudy, Exhaustive, Sequential, BlockParameter, ModelParameter, Variable, ExternalInput, MultisimDatastore}`
- **Operating Points & Steppable Simulation:** `Simulink.op.ModelOperatingPoint`, `Simulink.op.ModelBlockOperatingPoint`, `Simulation` (`initialize`, `start`, `step`, `pause`, `resume`, `stop`, `terminate`), `slsim.allowedModelChanges`
- **Profiling:** `Simulink.profiler.Data`, `generateReport`, `solverprofiler.{profileModel, getReportText}`
- **Programmatic Masks:** `Simulink.Mask`, `Simulink.MaskParameter`, `Simulink.Mask.Workspace`, `Simulink.Mask.Constraints`
- **`coder.*` Execution Shims:** `coder.{target, inline, unroll, varsize, const, nullcopy, extrinsic, columnMajor, rowMajor, isColumnMajor, isRowMajor, sameSizeBinaryOp}`

### Wave D — Authoring, Programmatic Debugger & Templates (`v1.5.0`)
- **MATLAB S-Functions & System Objects:** `Simulink.MSFcnRunTimeBlock` / `RunTimeBlock` + lifecycle callbacks (`setup`, `Start`, `Outputs`, `Update`, `Derivatives`, `Terminate`), System Object callbacks (`outputImpl`, `updateImpl`, `getSampleTimeImpl`, etc.)
- **Debugger (`sldebug`):** `sldebug`, `step`, `next`, `continue`, `run`, `stop`, `quit`, `break`, `tbreak`, `ebreak`, `xbreak`, `zcbreak`, `nanbreak`, `rbreak`, `states`, `slist`, `zclist`, `stimes`, `systems`, `where`, `status`, `probe`, `disp`, `trace`, `ashow`, `bshow`
- **Templates & Dependencies:** `Simulink.createFromTemplate`, `Simulink.exportToTemplate`, `Simulink.findTemplates`, `dependencies.{fileDependencyAnalysis, toolboxDependencyAnalysis}`

### Wave E — External Code, FMU & MLDATX/Parquet Integration (`v2.0.0`)
- **C/C++/Python/Rust & FMU:** `legacy_code`, `Simulink.SFunctionBuilder.*`, `Simulink.CodeImporter.*`, `Simulink.CustomCode.*`, `Simulink.RustImporter.*`, `Symbol`/`SymbolSpec`, `fmudialog.*`, `Simulink.fmuexport.*`, `mldatxfile`, `Simulink.sdi.Parquet.*`

### Out of Scope / Desktop-GUI & Proprietary Hardware
- SDI interactive UI preferences/tabs/cursors, `Simulink.dialog.*`, `Simulink.HMI.*`, `simulink.dashboard.*`, `uisim*` App Designer controls, `solverprofiler.explainWithAI`, `androidlib`, `arduino.supportpkg.*`, `legoev3`.
