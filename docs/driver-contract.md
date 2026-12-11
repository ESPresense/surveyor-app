# Phone walking driver v1

Transport for the first version: UTF-8 newline-delimited JSON, shared by the user.
One file contains one session header, ordered pose observations, and an optional
end marker. A crash can leave a missing end marker or a partial final line; an
importer may recover complete lines, must flag an incomplete session, and must
not silently ignore malformed lines in the middle.

The TypeScript unions and runtime parser in `src/driver/protocol.ts` are the
format definition. The native Swift recorder emits that same format.

- `sessionId` and `frameId`: the same random UUID, replaced on every start.
- `driver`: `phone-arkit`; capabilities: pose only, no navigation or docking.
- `floorId`: user-selected Companion floor; never inferred from ARKit altitude.
- `beaconId`: the external tag carried beside the phone, not a phone BLE identity.
- Positions are meters in a gravity-aligned right-handed local frame: x right,
  y forward (negative ARKit z), z up (ARKit y). Origin/yaw are arbitrary at start.
- `heading`: radians, counterclockwise from local +x, projected camera forward.
- `observedAt`: Unix seconds derived from ARFrame uptime and an epoch offset
  captured at session start. `monotonicTime` retains ARKit's uptime timestamp.
- No heartbeat is a new pose. Tracking state and scene-depth presence belong to
  each actual frame, which is persisted before its UI event is emitted.

`PhoneSurveyDriver.consume(line)` requires a matching `Registration` containing
frame ID, floor ID, revision, yaw rotation in radians, and x/y/z translation in
meters. It emits a `RegisteredPose` with `frameId` set to `floor:<floorId>` and the
original frame retained in `sourceFrameId`, or null for headers/end/invalid-quality poses.
It throws for malformed data, cross-session/floor/frame input, and reordered
sequence numbers or monotonic timestamps. A driver instance handles one session.

The registration is a rigid transform; scale is fixed because ARKit uses meters.
Do not estimate a scale factor merely to hide trajectory drift. Fit registration
from spatially separated reference points and assess error on independent points.
Tag position differs from the camera center unless mounted close; this version
does not compensate a moving hand-to-tag lever arm.

## Service integration still required

Add this adapter to the Surveyor service's future driver registry/import API.
Associate RSSI only with the bound tag, retain source and receive timestamps,
measure phone/server clock offset and uncertainty, and refuse a time join when
uncertainty exceeds the survey's error budget. The phone's wall clock is not
assumed synchronized to the MQTT collector. Interpolation must be bounded and
must never cross tracking loss, session boundaries, or map-registration changes.

No calibration writes or persistent Companion anchors are performed by this app.
A future live connection should authenticate, expose quality/freshness explicitly,
and use the same observation model. Mesh/floor-plan export and saved ARWorldMap
relocalization are separate future features; LiDAR reconstruction is currently
used in the ARKit session but its geometry is not transmitted.
