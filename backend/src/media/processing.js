import sharp from 'sharp';
import { fileTypeFromFile } from 'file-type';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { rename, stat } from 'node:fs/promises';
import { MediaError } from './config.js';
const exec = promisify(execFile);
sharp.cache({ memory: 32, files: 0, items: 20 });
sharp.concurrency(1);
export async function videoAvailable() {
  try { await exec('ffprobe', ['-version']); await exec('ffmpeg', ['-version']); return true; } catch { return false; }
}
async function probeVideo(input) {
    const { stdout } = await exec('ffprobe', ['-v', 'error', '-protocol_whitelist', 'file', '-show_streams', '-show_format', '-of', 'json', input], { timeout: 15000, maxBuffer: 1024 * 1024 });
    const info = JSON.parse(stdout), video = info.streams.find(s => s.codec_type === 'video');
    return { info, video };
}

export function displaySize(video) {
  const { width, height } = video;
  if (![width, height].every(n => Number.isSafeInteger(n) && n > 0)) throw new RangeError('width/height');
  const angle = Number(video.side_data_list?.find(d => d.rotation != null)?.rotation ?? video.tags?.rotate ?? 0);
  return Math.abs(angle) % 180 === 90 ? { width: height, height: width } : { width, height };
}

function videoMetadata({info, video}) {
  const durationMs = Math.round(Number(info.format?.duration) * 1000);
  if (!Number.isSafeInteger(durationMs) || durationMs <= 0) throw new RangeError('duration');
  return {...displaySize(video), durationMs};
}

export async function storedDimensions(input, type) {
  if (type === 'video') return videoMetadata(await probeVideo(input));
  const metadata = await sharp(input, { limitInputPixels: 40000000 }).metadata();
  return displaySize(metadata.autoOrient ?? metadata);
}

export async function processMedia(input, output, thumbnail, config) {
  const kind = await fileTypeFromFile(input);
  const size = (await stat(input)).size;
  if (['image/jpeg','image/png','image/webp','image/heic','image/heif'].includes(kind?.mime)) {
    if (size > config.imageBytes) throw new MediaError(413, 'Images must be 15 MB or smaller (server limit).');
    const options = { limitInputPixels: 40000000, failOn: 'warning', animated: false };
    let dimensions;
    try {
      dimensions = await sharp(input, options).rotate().resize(config.menuPage?3600:2400, config.menuPage?3600:2400, { fit: 'inside', withoutEnlargement: true }).jpeg({ quality: config.menuPage?92:85 }).timeout({ seconds: 30 }).toFile(output);
      await sharp(output, options).resize(480, 480, { fit: 'inside', withoutEnlargement: true }).jpeg({ quality: 75 }).toFile(thumbnail);
    } catch { throw new MediaError(415, 'Image cannot be safely decoded. Export HEIC as JPEG if conversion is unavailable.'); }
    return { type: 'image', width: dimensions.width, height: dimensions.height, mime: 'image/jpeg', bytes: (await stat(output)).size + (await stat(thumbnail)).size };
  }
  if (!['video/mp4', 'video/quicktime', 'video/x-m4v'].includes(kind?.mime)) throw new MediaError(415, 'Choose a JPEG, PNG, WebP, supported HEIC, MP4 or MOV file.');
  if (!await videoAvailable()) throw new MediaError(503, 'Video processing is unavailable. Try again later. / معالجة الفيديو غير متاحة. حاول لاحقًا.');
  try {
    const { info, video } = await probeVideo(input);
    if (!video || !['h264','hevc'].includes(video.codec_name) || !Number.isFinite(Number(info.format.duration)) || Number(info.format.duration) <= 0 || Number(info.format.duration) > 60 || video.width * video.height > 9000000) throw new Error('Unsupported video');
    await exec('ffmpeg', ['-nostdin', '-v', 'error', '-protocol_whitelist', 'file', '-i', input, '-frames:v', '1', '-vf', 'scale=480:480:force_original_aspect_ratio=decrease,setsar=1', '-y', thumbnail], { timeout: 30000, maxBuffer: 65536 });
    await rename(input, output);
    return { type: 'video', ...videoMetadata({info, video}), mime: kind.mime === 'video/quicktime' ? kind.mime : 'video/mp4', bytes: size + (await stat(thumbnail)).size };
  } catch { throw new MediaError(415, 'Use a playable H.264/HEVC MP4 or MOV, up to 60 seconds and 4K.'); }
}
