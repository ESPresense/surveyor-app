# Third-party notices

The Surveyor application code is licensed under PolyForm Perimeter 1.0.1.
Third-party software and template material retain their respective licenses.
The native build bundles the application and RTAB-Map notices as resources.
The Expo notice below is retained for historical template material.

## Expo application template

The initial application scaffold and retained template material came from
create-expo-app. Its original license follows.

The MIT License (MIT)

Copyright (c) 2015-present 650 Industries, Inc. (aka Expo)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## RTAB-Map native localization base

Source: https://github.com/introlab/rtabmap
Pinned revision: 1bebc5396dbd8d9ac2cf3b90d53c22638a2c3ea5
License: BSD-3-Clause; full copyright, conditions, and disclaimer are retained
in `vendor/rtabmap/LICENSE` and must accompany native binary distributions.

The development scripts use upstream's iOS dependency archive from release
0.23.1 (SHA-256 ec84a34adacb09a851e14dff4f351114f92aca261ad36df8906b8c2945a28747).
It is an evaluation dependency set, not a blanket BSD licensing determination:
its enabled OpenCV nonfree modules and solver/geometry dependencies have their
own terms. A distributable product needs an explicitly selected, reviewed build.
