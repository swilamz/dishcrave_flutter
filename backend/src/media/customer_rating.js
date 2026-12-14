// Position zero is one star. Never copy arbitrary fields from stored maps.
export function fromDistribution(distribution) {
  if (!Array.isArray(distribution) || distribution.length !== 5 ||
      !distribution.every(n => Number.isSafeInteger(n) && n >= 0)) return null;
  const count = distribution.reduce((total, n) => total + n, 0);
  const sum = distribution.reduce((total, n, i) => total + (i + 1) * n, 0);
  if (!Number.isSafeInteger(count) || !Number.isSafeInteger(sum)) return null;
  return { count, average: count ? sum / count : null, distribution: [...distribution] };
}

export function checkedCustomerRating(value) {
  const summary = fromDistribution(value?.distribution);
  return summary && value.count === summary.count && value.average === summary.average ? summary : null;
}
