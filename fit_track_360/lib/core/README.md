# core

Aquí va la infraestructura compartida (red, errores, AsyncState, sesión segura, conectividad).

- `units/`: `MeasurementUnits` (kg/lb, km/mi: conversión, captura y formato) y `UnitsPreference` (preferencia del perfil compartida por los ViewModels). El API siempre recibe kg y km (A-07).
