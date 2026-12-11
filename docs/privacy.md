# Privacy and data handling

The current app processes camera and LiDAR data on the device through ARKit to
track the phone. It does not save or send camera frames, photos, video, depth
images, or reconstructed meshes. It records phone positions, heading, tracking
quality, timestamps, a random session identifier, the BLE tag ID entered by the
user, and the floor ID entered by the user.

Recordings are files in the app's private Documents/surveys directory. They are
kept until the app's data is removed. The first UI exports only the latest file;
a history/deletion interface remains a release requirement. OS backup settings
may include app files. Export opens the operating system share sheet, and the
recipient or destination the user selects then receives the file. Positions and
timestamps can reveal home geometry and presence patterns; only share with a
trusted destination.

There is no account, developer-operated backend, analytics, advertising, automatic
upload, or in-app payment in the current implementation. Verify all dependencies
and final build behavior before completing Apple's App Privacy answers. This is
source documentation, not yet a hosted App Store privacy-policy URL. The
publisher must supply a contact address and public policy/support URLs before release.
