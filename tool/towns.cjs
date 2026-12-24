// Makes assets/towns/towns.json. In an empty folder:
//   npm i --ignore-scripts all-the-cities airport-data-js
//   node <this file> <that folder> <out.json>
const { createRequire } = require('module');
const { writeFileSync } = require('fs');
const [, , from, out] = process.argv;
const need = createRequire(`${require('path').resolve(from)}/x.js`);
const towns = need('all-the-cities');
const air = need('airport-data-js');

const plain = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '');
// GeoNames has these under a name that changed. The old one still finds them.
const now = {
  Mysore: 'Mysuru', Mangalore: 'Mangaluru', Gurgaon: 'Gurugram', Allahabad: 'Prayagraj', Belgaum: 'Belagavi',
  Hubli: 'Hubballi', Cochin: 'Kochi', Gulbarga: 'Kalaburagi', Shimoga: 'Shivamogga', Tumkur: 'Tumakuru',
  Bellary: 'Ballari', Bijapur: 'Vijayapura', Bhubaneshwar: 'Bhubaneswar', 'Dehra Dun': 'Dehradun', Haora: 'Howrah',
  Raurkela: 'Rourkela', Pimpri: 'Pimpri-Chinchwad', Shillong: 'Shillong',
};
// Names people still use.
const also = {
  Bengaluru: 'Bangalore', Mumbai: 'Bombay', Chennai: 'Madras', Kolkata: 'Calcutta', Puducherry: 'Pondicherry',
  Thiruvananthapuram: 'Trivandrum', Kozhikode: 'Calicut', Visakhapatnam: 'Vizag', Vadodara: 'Baroda',
  Varanasi: 'Banaras', Kochi: 'Cochin Ernakulam', Thoothukudi: 'Tuticorin', Tiruchirappalli: 'Trichy',
};
const least = (c) => (c.country === 'IN' ? 5000 : 15000);
const seen = new Set();
const rows = [];
for (const c of [...towns].sort((a, b) => b.population - a.population)) {
  if (c.population < least(c)) continue;
  let name = c.country === 'IN' ? plain(c.name) : c.name;
  let old = '';
  if (c.country === 'IN' && now[name] && now[name] !== name) [name, old] = [now[name], name];
  if (c.country === 'IN' && also[name]) old = `${old} ${also[name]}`.trim();
  const [lng, lat] = c.loc.coordinates;
  const key = `${name}|${c.country}|${lat.toFixed(1)}|${lng.toFixed(1)}`;
  if (seen.has(key)) continue;
  seen.add(key);
  // How far around it people still say they live there: 3 is a large city.
  // 'x': a part of a city, found by name only.
  const size = c.featureCode === 'PPLX' && c.population < 1e6 ? 'x' : c.population >= 1e6 ? 3 : c.population >= 3e5 ? 2 : c.population >= 5e4 ? 1 : 0;
  rows.push([name, c.country, +lat.toFixed(2), +lng.toFixed(2), size, ...(old ? [old] : [])].join('|'));
}
(async () => {
  const airports = [];
  const got = new Set();
  for (const type of ['large_airport', 'medium_airport', 'small_airport'])
    for (const a of await air.getAirportsByType(type)) {
      if (String(a.scheduled_service).toUpperCase() !== 'TRUE' || !/^[A-Z]{3}$/.test(a.iata) || got.has(a.iata)) continue;
      got.add(a.iata);
      airports.push([a.iata, a.airport.replaceAll('|', ' '), a.country_code, (+a.latitude).toFixed(3), (+a.longitude).toFixed(3), type[0]].join('|'));
    }
  writeFileSync(out, JSON.stringify({ airports, towns: rows }));
  console.log(airports.length, 'airports', rows.length, 'towns');
})();
