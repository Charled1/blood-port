// Amounts are whole cents. This is the original that the Blood version must match.
export function shipping({ price, count, member }) {
  const sum = price * count
  if (member || sum >= 5000) return 0
  return count > 10 ? 1295 : 795
}
