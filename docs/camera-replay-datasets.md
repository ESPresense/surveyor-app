# Recorded camera input for SLAM testing

Use recorded RGB-D input to exercise RTAB-Map independently of Apple's live
ARKit tracking. This is backend replay, not an emulated ARKit camera. Ground
truth belongs only in evaluation; feeding it in as odometry would make a
localization/speed benchmark misleading.

## First choice: TUM RGB-D

[Dataset and license](https://cvg.cit.tum.de/data/datasets/rgbd-dataset),
[sequence descriptions](https://cvg.cit.tum.de/data/datasets/rgbd-dataset/download).
Timestamped color/depth frames, calibration, and motion-capture ground truth.
Data: CC BY 4.0; accompanying code: BSD-2-Clause. Cite Sturm et al., IROS 2012.

Start with `freiburg1_xyz` for basic motion/debugging, `freiburg1_desk` for loops,
then `freiburg2_large_with_loop` for a longer trajectory and
`freiburg2_360_kidnap` for loss/recovery. These are laboratory sequences, not proof
of robustness in a full house. The xyz archive is 448,204,271 bytes (~427 MiB).

Download into ignored `.build/datasets/` and extract there. Then:

```sh
python3 scripts/replay/prepare_tum.py .build/datasets/rgbd_dataset_freiburg1_xyz
```

This validates paths and timestamps, pairs RGB/depth uniquely within 20 ms,
and creates `rgb_sync`/`depth_sync` links for upstream's
[`rtabmap-rgbd_dataset`](https://github.com/introlab/rtabmap/blob/master/tools/RgbdDataset/main.cpp).
It preserves original depth pixels and timestamps; the upstream reader handles
TUM calibration and depth conversion. Retain the `freiburgN` directory name,
which that reader uses to choose the corresponding camera calibration.
Ground-truth metadata is retained solely for scoring.

The reader is a desktop/host tool; it is not included in the device build script.
A later replay entry point can feed the same backend on a simulator-compatible
build. The published iPhoneOS library archive cannot be linked into a simulator.

## Further choices

- [OpenLORIS-Scene](https://lifelong-robotic-vision.github.io/dataset/scene.html):
  repeated home/corridor/office runs with changing conditions, aligned RGB-D,
  IMU, calibration, and reference trajectories. Cameras were mounted around 1 m
  high. Particularly relevant to persistence/relocalization. Ignore wheel
  odometry for a phone-only test. Dataset license and download terms still need
  verification; access information includes a registration form.
- [Apple ARKitScenes](https://github.com/apple-aiml-research/ARKitScenes):
  Apple-LiDAR indoor RGB-D, poses, and reconstruction; useful for sensor-domain
  realism. Its [custom license](https://github.com/apple-aiml-research/ARKitScenes/blob/main/LICENSE)
  includes conditional commercial-use eligibility, not a standard MIT/BSD
  grant. Inspect the applicable data terms before adoption. Supplied poses are
  not independent evidence that our localization algorithm works.

Replay should report estimated trajectory error, speed error, accepted/rejected
loop closures, lost intervals, and relocalization latency. Test a later traversal
against a map made from an earlier traversal. Never score a map on the same
frames alone and call that saved-map relocalization. Physical-device tests are
still needed for ARKit tracking, phone depth noise, thermal load, and camera
handling.
