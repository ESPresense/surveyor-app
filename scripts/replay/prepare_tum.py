#!/usr/bin/env python3
"""Associate original TUM RGB/depth streams for rtabmap-rgbd_dataset.

Does not use ground-truth poses as odometry. Original data must be downloaded
separately under its CC BY 4.0 terms; only links and metadata are created here.
"""
import argparse
import bisect
import json
import math
from pathlib import Path


def read_stream(root, filename):
    samples = []
    for line in (root / filename).read_text().splitlines():
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        stamp, name = line.split()
        stamp = float(stamp)
        image = (root / name).resolve()
        if not math.isfinite(stamp) or not image.is_relative_to(root) or not image.is_file():
            raise ValueError(f'Invalid sample in {filename}: {line}')
        samples.append((stamp, image))
    samples.sort()
    if len({stamp for stamp, _ in samples}) != len(samples):
        raise ValueError(f'Duplicate timestamps in {filename}')
    return samples


def associate(rgb, depth, tolerance):
    """Greedily select closest unique pairs within the time tolerance."""
    stamps = [stamp for stamp, _ in depth]
    candidates = []
    for i, (stamp, _) in enumerate(rgb):
        start = bisect.bisect_left(stamps, stamp - tolerance)
        stop = bisect.bisect_right(stamps, stamp + tolerance)
        for j in range(start, stop):
            candidates.append((abs(stamp - stamps[j]), i, j))
    used_rgb, used_depth, pairs = set(), set(), []
    for delta, i, j in sorted(candidates):
        if i not in used_rgb and j not in used_depth:
            used_rgb.add(i)
            used_depth.add(j)
            pairs.append((i, j, delta))
    return sorted(pairs)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dataset', type=Path)
    parser.add_argument('--max-difference', type=float, default=0.02)
    args = parser.parse_args()
    if not math.isfinite(args.max_difference) or args.max_difference <= 0:
        parser.error('max-difference must be finite and positive')
    root = args.dataset.resolve()
    rgb = read_stream(root, 'rgb.txt')
    depth = read_stream(root, 'depth.txt')
    pairs = associate(rgb, depth, args.max_difference)
    if not pairs:
        parser.error('No associated RGB/depth frames')
    # Refuse to merge an old association or overwrite sensor files.
    destinations = [root / 'rgb_sync', root / 'depth_sync']
    if any(p.exists() for p in destinations):
        parser.error('rgb_sync/depth_sync already exist; use a fresh dataset directory')
    for folder in destinations:
        folder.mkdir()
    for i, j, _ in pairs:
        stamp, color = rgb[i]
        _, distance = depth[j]
        name = f'{stamp:.6f}.png'
        (destinations[0] / name).symlink_to(color)
        (destinations[1] / name).symlink_to(distance)
    summary = {
        'source': 'TUM RGB-D Benchmark', 'license': 'CC-BY-4.0',
        'citation': 'Sturm et al., A Benchmark for the Evaluation of RGB-D SLAM Systems, IROS 2012',
        'rgb_frames': len(rgb), 'depth_frames': len(depth), 'associated_frames': len(pairs),
        'maximum_pair_difference_seconds': max(delta for _, _, delta in pairs),
        'tolerance_seconds': args.max_difference,
        'ground_truth_role': 'evaluation only, never estimator odometry',
    }
    (root / 'surveyor-replay.json').write_text(json.dumps(summary, indent=2) + '\n')
    print(json.dumps(summary, indent=2))


if __name__ == '__main__':
    main()
