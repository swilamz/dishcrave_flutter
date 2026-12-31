import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import sharp from 'sharp';
import { processMedia, storedDimensions, displaySize } from '../src/media/processing.js';

async function files(t) {
  const dir = await mkdtemp(join(tmpdir(), 'dimensions-'));
  t.after(() => rm(dir, {recursive: true, force: true}));
  return ['source.mp4', 'input', 'out.media', 'thumbnail.jpg'].map(name => join(dir, name));
}

test('photo dimensions reflect EXIF orientation and actual output resize', async t => {
  const [, input, output, thumb] = await files(t);
  await sharp({create:{ width:3200, height:1800, channels:3, background:'red' }})
    .withMetadata({orientation:6}).jpeg().toFile(input);
  const result = await processMedia(input, output, thumb, {imageBytes: 15000000});
  assert.deepEqual([result.width, result.height], [1350,2400]);
  assert.deepEqual(await storedDimensions(output,'image'), {width:1350,height:2400});
});

test('rotated phone video, autorotated poster and stored file share display orientation', async t => {
  const [source,input,output,thumb] = await files(t);
  const ffmpeg = (...args) => execFileSync('ffmpeg', ['-v','error',...args]);
  ffmpeg('-f','lavfi','-i','testsrc2=size=640x360:duration=0.2','-c:v','libx264',source);
  const major = Number(execFileSync('ffmpeg',['-version'],{encoding:'utf8'}).match(/version n?(\d+)/)?.[1]);
  if (major >= 6) ffmpeg('-display_rotation','90','-i',source,'-c','copy','-f','mp4',input);
  else ffmpeg('-i',source,'-c','copy','-metadata:s:v:0','rotate=90','-f','mp4',input);
  const result = await processMedia(input,output,thumb,{});
  assert.deepEqual([result.width,result.height],[360,640]);
  assert.deepEqual(await storedDimensions(output,'video'),{width:360,height:640});
  const poster = await sharp(thumb).metadata();
  assert.deepEqual([poster.width,poster.height],[270,480]);
  assert.deepEqual(displaySize({width:640,height:360,tags:{rotate:'-90'}}),{width:360,height:640});
  assert.deepEqual(displaySize({width:640,height:360,tags:{rotate:'180'}}),{width:640,height:360});
});
