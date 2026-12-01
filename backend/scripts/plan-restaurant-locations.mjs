import { readFile } from 'node:fs/promises';
import { planRestaurantLocations } from '../src/media/restaurant_location_evidence.js';

const [catalogFile, evidenceFile, extra] = process.argv.slice(2);
if (!catalogFile || !evidenceFile || extra) {
  console.error('Usage: node backend/scripts/plan-restaurant-locations.mjs <catalog.json> <reviewed-evidence.json>');
  process.exitCode = 1;
} else {
  const [catalog, evidence] = await Promise.all([catalogFile, evidenceFile]
    .map(async path => JSON.parse(await readFile(path, 'utf8'))));
  console.log(JSON.stringify({ mode: 'review-only', changes: planRestaurantLocations(catalog.restaurants, evidence) }, null, 2));
}
