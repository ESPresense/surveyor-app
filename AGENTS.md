# ESPresense Surveyor

Native iPhone SLAM/localization POC. Continuous phone location is the priority;
a rough map supports an external transform to a hand-drawn plan.

- Native application extensions live in `native/Overlay/`; testable motion and
  coordinate logic lives in `native/Sources/SurveyorCore/`.
- RTAB-Map is pinned in `vendor/rtabmap`. Never edit that submodule directly;
  keep changes as reviewed patches or overlays applied by `scripts/native/` to
  an ignored staging copy. Preserve upstream licenses and notices.
- Maintain one ARSession via upstream's capture path. Do not create a second
  tracking session for speed or UI. Never differentiate loop-corrected global
  positions to estimate physical speed.
- Do not fabricate tracking on unsupported hardware. Simulator replay must be
  clearly labeled; keep ground-truth/reference poses out of estimator input.
- Never reuse house registration with a different saved map or session origin.
  Validate the database fingerprint, units, axes, and matrix convention.
- Run native Swift tests, replay-import tests, shell/Ruby syntax checks, and the
  appropriate native app build before declaring work done. A simulator replay
  does not prove physical LiDAR/ARKit behavior.
- Keep real home geometry and beacon identifiers out of Git. Downloaded public
  datasets, recordings, generated projects, and build output belong in `.build/`.
- Do not publish App Store builds, incur build charges, or change store pricing
  without explicit authorization.
- Repository changes go through a PR; use paseo-fresh for each owned PR and
  check existing feedback.
