import io, json,hashlib, tempfile, unittest, zipfile
from pathlib import Path
import importlib.util
module=importlib.util.spec_from_file_location('release_packager',Path(__file__).with_name('package.py'))
p=importlib.util.module_from_spec(module);module.loader.exec_module(p)

class Cases(unittest.TestCase):
 def setUp(self):
  self.home=tempfile.TemporaryDirectory();self.addCleanup(self.home.cleanup)
  self.root=Path(self.home.name);self.web=self.root/'web-arcade';browser=self.web/'browser';browser.mkdir(parents=True)
  for name in ('boot','transport'):(browser/(name+'.mjs')).write_text('export {}')
  self.dist=self.web/'wheel'/'dist';self.dist.mkdir(parents=True)
  (self.dist/'client.js').write_text('export {}');(self.dist/'index.html').write_text('<html>\n<script type="module" src="client.js"></script></html>')
 def test_immutable_output_reproducible_sorted_boots_first(self):
  (self.dist/'meta.d.ts').write_text('export {}')
  first,desc=p.make(self.root,'1.0',['wheel']);second,_=p.make(self.root,'1.0',['wheel']);self.assertEqual(first,second)
  payload=first['wheel-1.0.zip'];self.assertEqual(desc['status'],'candidates_only')
  self.assertEqual(desc['artifacts'][0]['sha256'],hashlib.sha256(payload).hexdigest())
  with zipfile.ZipFile(io.BytesIO(payload)) as z:
   self.assertEqual(z.testzip(),None);self.assertEqual(z.namelist(),sorted(z.namelist()));self.assertNotIn('meta.d.ts',z.namelist())
   self.assertEqual(json.loads(z.read('voiceup-arcade/package.json'))['slug'],'wheel')
   doc=z.read('index.html');self.assertLess(doc.index(b'boot.mjs'),doc.index(b'client.js'))
   self.assertIn('voiceup-arcade/transport.mjs',z.namelist())
 def test_reject_symlink_even_for_regular_input_target(self):
  (self.dist/'copy.js').symlink_to(self.dist/'client.js')
  with self.assertRaisesRegex(ValueError,'non-regular'):p.make(self.root,'1.0',['wheel'])
 def test_missing_dist_explicitly_fails(self):
  with self.assertRaises(FileNotFoundError):p.make(self.root,'1.0',['wheel','chess'])
 def test_absent_asset_does_not_package(self):
  (self.dist/'client.js').unlink()
  with self.assertRaisesRegex(ValueError,'script'):p.make(self.root,'1.0',['wheel'])
 def test_refuses_duplicate_bootstrap_paths(self):
  (self.dist/'voiceup-arcade').mkdir()
  with self.assertRaisesRegex(ValueError,'reserved'):p.make(self.root,'1.0',['wheel'])
if __name__=='__main__':unittest.main()
