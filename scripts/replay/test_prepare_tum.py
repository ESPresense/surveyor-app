import tempfile
import unittest
from pathlib import Path
from prepare_tum import associate, read_stream

class AssociationTests(unittest.TestCase):
    def test_closest_unique_pairs_do_not_reuse_depth_frames(self):
        rgb=[(1.0, None),(1.01,None),(2.0,None)]
        depth=[(1.009,None),(2.1,None)]
        pairs=associate(rgb,depth,0.02)
        self.assertEqual([(i,j) for i,j,_ in pairs],[(1,0)])
    def test_unsynchronized_frames_are_not_fabricated(self):
        self.assertEqual(associate([(1.0,None)],[(1.1,None)],0.02),[])
    def test_read_rejects_paths_outside_dataset(self):
        with tempfile.TemporaryDirectory() as folder:
            parent=Path(folder)
            root=parent/'dataset'
            root.mkdir()
            (parent/'outside.png').touch()
            (root/'rgb.txt').write_text('1.0 ../outside.png\n')
            with self.assertRaises(ValueError): read_stream(root,'rgb.txt')
    def test_duplicate_and_invalid_times_are_rejected(self):
        for rows in ['1.0 image.png\n1.0 image.png\n','nan image.png\n']:
            with tempfile.TemporaryDirectory() as folder:
                root=Path(folder)
                (root/'image.png').touch()
                (root/'rgb.txt').write_text(rows)
                with self.assertRaises(ValueError): read_stream(root,'rgb.txt')

if __name__=='__main__': unittest.main()
