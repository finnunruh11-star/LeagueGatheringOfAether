// Generate gameplay facts only, not Riot descriptions or artwork.
// Input: https://ddragon.leagueoflegends.com/cdn/9.22.1/data/en_US/item.json
const fs = require('node:fs');
const path = require('node:path');
const source = JSON.parse(fs.readFileSync(process.argv[2], 'utf8')).data;
const root = path.resolve(__dirname, '..');
const aliases = {
  1001: 'boots', 3047: 'plated_steelcaps', 3068: 'sunfire_aegis',
  3151: 'liandrys_anguish', 3152: 'hextech_rocketbelt', 3285: 'ludens_tempest',
  3222: 'mikaels_blessing', 3028: 'chalice_of_blessing', 3024: 'glacial_buckler',
  3007: 'archangels_staff', 3008: 'manamune', 3029: 'rod_of_ages',
  3073: 'tear_of_the_goddess', 3003: 'archangels_staff', 3004: 'manamune',
  3027: 'rod_of_ages', 3070: 'tear_of_the_goddess',
};
const enchantments = {1400: 'warrior_stalker', 1412: 'warrior_skirmisher',
  1401: 'cinderhulk_stalker', 1413: 'cinderhulk_skirmisher',
  1402: 'runic_echoes_stalker', 1414: 'runic_echoes_skirmisher',
  1416: 'bloodrazor_stalker', 1419: 'bloodrazor_skirmisher'};
const idFor = id => enchantments[id] || aliases[id] ||
  source[id].name.toLowerCase().replace(/['’]/g, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');
const statKeys = {FlatHPPoolMod: 'max_hp', FlatMPPoolMod: 'max_mana',
  FlatPhysicalDamageMod: 'attack_damage', FlatMagicDamageMod: 'ability_power',
  FlatArmorMod: 'armor', FlatSpellBlockMod: 'magic_resist', PercentAttackSpeedMod: 'bonus_attack_speed',
  FlatCritChanceMod: 'crit_chance', PercentLifeStealMod: 'lifesteal', FlatMovementSpeedMod: 'move_speed',
  PercentMovementSpeedMod: 'move_speed_bonus', FlatHPRegenMod: 'hp_regen', FlatMPRegenMod: 'mana_regen'};
const selected = Object.entries(source).filter(([id, s]) => s.maps['10'] &&
  !s.requiredChampion && !s.requiredAlly && !s.tags.includes('Trinket') &&
  !['3003', '3004', '3027', '3070'].includes(id) &&
  (+id < 3671 || +id > 3675) &&
  (s.gold.purchasable || ['3040', '3042'].includes(id)));
const allowed = new Set(selected.map(([id]) => idFor(id)));
const items = {};
for (const [id, s] of selected) {
  const stats = {};
  for (const [key, value] of Object.entries(s.stats)) {
    if (statKeys[key]) stats[statKeys[key]] = value;
  }
  const plain = s.description.replace(/<[^>]+>/g, ' ');
  for (const [pattern, key, scale] of [
    [/\+([\d.]+)% Cooldown Reduction/, 'cooldown_reduction', 0.01],
    [/\+([\d.]+)% Base Health Regen/, 'hp_regen_percent', 0.01],
    [/\+([\d.]+)% Base Mana Regen/, 'mana_regen_percent', 0.01],
    [/\+([\d.]+) Lethality/, 'lethality', 1],
    [/\+([\d.]+)% (?:Healing and Shielding|Heal and Shield) Power/, 'heal_power', 0.01],
  ]) {
    const match = plain.match(pattern);
    if (match) stats[key] = +match[1] * scale;
  }
  if (s.description.includes('Passive - Haste:')) {
    stats.cooldown_reduction = (stats.cooldown_reduction || 0) + 0.1;
  }
  if (id === '3170') stats.tenacity = 0.35;
  if (id === '3111') stats.tenacity = 0.3;
  if (id === '3135') stats.magic_pen_percent = 0.4;
  if (id === '3020') stats.magic_pen = 18;
  const itemId = idFor(id);
  const from = (s.from || []).map(idFor);
  if (from.some(component => !allowed.has(component))) {
    throw new Error(`${itemId}: missing component ${from.filter(c => !allowed.has(c)).join(', ')}`);
  }
  const support = +id >= 3304 && +id <= 3312;
  const jungle = s.description.includes('Monster Hunter') || !!enchantments[id];
  const rarity = !s.gold.purchasable ? 'transform' : s.tags.includes('Consumable') ? 'consumable' :
    jungle ? 'jungle' : s.tags.includes('Boots') ? (id === '1001' ? 'basic' : 'boots') :
    support && (+id === 3304 || +id === 3307 || +id === 3310) ? 'starter' :
    (s.into || []).some(n => source[n] && allowed.has(idFor(n))) ? (s.from ? 'epic' : 'basic') : 'legendary';
  items[itemId] = {source_id: id, name: s.name, cost: s.gold.total, sell: s.gold.sell,
    from, stats, tags: s.tags, rarity, buyable: s.gold.purchasable && s.inStore !== false};
  if (support || jungle) items[itemId].group = ['income'];
}
fs.writeFileSync(path.join(root, 'items', '_treeline922.json'),
  JSON.stringify({patch: '9.22', source: 'https://ddragon.leagueoflegends.com/cdn/9.22.1/data/en_US/item.json', items}, null, 2) + '\n');
console.log(`Generated ${Object.keys(items).length} historical Treeline items.`);
