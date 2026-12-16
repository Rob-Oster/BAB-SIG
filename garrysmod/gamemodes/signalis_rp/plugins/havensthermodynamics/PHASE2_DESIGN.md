# Haven's Thermodynamics Phase 2 Design

This document defines the intended API for future fluid network simulation. Phase 1 stores fluid/pressure data on items; Phase 2 will consume those same fields.

## Core Rules

- A connected transport system can hold only one `substanceID` at a time.
- Attempting to insert a different substance into a non-empty system is rejected.
- Tick parity uses linear elapsed-time scaling (`rate * dt`) when enabled.
- Pressure safety behavior defaults to venting, not explosions.

## Planned Runtime API

### System registration

- `ix.thermo.RegisterNode(entity, nodeDef)`
  - `nodeDef.capacityL`
  - `nodeDef.pressureLimitAtm`
  - `nodeDef.allowedPhases` / `nodeDef.allowedSubstances`
- `ix.thermo.UnregisterNode(entity)`
- `ix.thermo.RegisterPipe(entity, pipeDef)`
  - `pipeDef.capacityL`
  - `pipeDef.flowRatePerSecond`
- `ix.thermo.UnregisterPipe(entity)`
- `ix.thermo.MarkNetworkDirty(entityOrSystemID)`

### Graph and systems

- `ix.thermo.RebuildNetworks()`
  - BFS/DFS connected components from dirty entities.
  - Each component emits a stable `systemID`.
- `ix.thermo.GetSystem(systemID)`
  - Returns `substanceID`, `totalVolumeL`, `averagePressureAtm`, `nodes`, `pipes`.

### Tick execution

- `ix.thermo.SimTick(dt, rawDelta)`
  - Resolve inserts/extracts queued since last tick.
  - Reject cross-substance inserts when system already has fluid.
  - Move volume across edges using `flowRatePerSecond * dt`.
  - Apply pressure balancing and clamp/vent behavior.

## Entity Contract

Network entities should expose lightweight hooks:

- `ENT:GetThermoConnectors()` returns attachment points for graph links.
- `ENT:CanThermoConnectTo(otherEnt, thisConnector, otherConnector)` for custom adjacency filtering.
- `ENT:OnThermoStateChanged(systemSnapshot)` for visuals and gauges.

## Save/Persistence Strategy

- Item-contained fluids remain in item instance data (`currentlyStored`, `currentVolume`, `pressure`).
- World network state is reconstructed on map init from entities and persistent per-entity fill data.
- No per-tick DB writes; flush state only on save or entity removal.
