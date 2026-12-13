"""Author the shared Legacy/blessing catalogue. No generated gameplay code.
Run from the game root. The account-service copy is checked by tests.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
branches = [dict(id=i, name=n, color=c, motto=m) for i,n,c,m in [
 ('combat','Combat','e37872','Choose your moment. Make it count.'),
 ('survival','Survival','75b8e4','A second of courage. A lifetime remembered.'),
 ('exploration','Exploration','86c799','The road always has another story.'),
 ('fortune','Fortune','e8c777','Nothing ventured. Nothing found.'),
 ('void','Void Arts','b592e7','Listen to what lies between the stars.')]]
nodes=[]
def mod(stat, value, **when):
 return dict(stat=stat,value=value,when=when)
def tier(branch, level, rows):
 for name,description,icon,mods in rows:
  nodes.append(dict(id=branch+'_'+name.lower().replace("'",'').replace(' ','_'),branch=branch,tier=level,
   cost=[1,1,2,2,3][level-1],name=name,description=description,icon=icon,modifiers=mods))
tier('combat',1,[
 ('Sharpened Instinct','Deal 4% more damage to enemies above 90% health.','sword',[mod('damage',.04,enemy_hp_above=.9)]),
 ('Executioner','Deal 6% more damage to enemies below 20% health.','skull',[mod('damage',.06,enemy_hp_below=.2)]),
 ('Steady Hand','Gain 3% fire rate while above 80% health.','bow',[mod('fire_rate',.03,hp_above=.8)])])
tier('combat',2,[
 ('Precision','After 5 seconds without taking damage, deal 4% more damage. Taking damage ends the bonus.','eye',[mod('damage',.04,unharmed=5)]),
 ('Spellweaver','Gain 8% mana regeneration while below 40% mana.','star',[mod('mana_regen',.08,mp_below=.4)]),
 ('Blood Tempo','Gain 5% fire rate below 50% health.','heart',[mod('fire_rate',.05,hp_below=.5)])])
tier('combat',3,[
 ('Measured Force','Deal 5% more damage, with 3% less fire rate.','sword',[mod('damage',.05),mod('fire_rate',-.03)]),
 ('Quickdraw','Gain 6% fire rate, but deal 3% less damage.','bow',[mod('fire_rate',.06),mod('damage',-.03)]),
 ('Arcane Reserve','Deal 5% more damage while above 75% mana.','star',[mod('damage',.05,mp_above=.75)])])
tier('combat',4,[
 ('Glass Cannon','Deal 7% more damage and take 5% more damage.','sword',[mod('damage',.07),mod('damage_taken',.05)]),
 ('Giant Slayer','Deal 5% more damage to bosses.','skull',[mod('damage',.05,boss=True)]),
 ('Unbroken Focus','Gain 5% fire rate after 10 seconds without taking damage.','eye',[mod('fire_rate',.05,unharmed=10)])])
tier('combat',5,[
 ('Patient Hunter','Deal 7% more damage after 8 seconds unharmed, with 3% less movement speed.','eye',[mod('damage',.07,unharmed=8),mod('move_speed',-.03)]),
 ('Desperate Strength','Deal 10% more damage below 30% health.','heart',[mod('damage',.10,hp_below=.3)]),
 ('Battle Balance','Gain 4% damage and 3% fire rate, but 5% less maximum mana.','sword',[mod('damage',.04),mod('fire_rate',.03),mod('mp',-.05)])])
tier('survival',1,[
 ('Healthy Spirit','Gain 3% maximum health.','heart',[mod('hp',.03)]),
 ('Natural Recovery','Gain 8% health regeneration outside combat. Combat ends after 8 seconds without attacking or taking damage.','leaf',[mod('health_regen',.08,out_combat=8)]),
 ('Iron Thread','Gain 2 Defence.','shield',[mod('defense_flat',2)])])
tier('survival',2,[
 ('Second Wind','Gain 12% health regeneration below 40% health.','leaf',[mod('health_regen',.12,hp_below=.4)]),
 ('Emergency Rush','Gain 5% movement speed below 25% health, with 3% less damage.','boot',[mod('move_speed',.05,hp_below=.25),mod('damage',-.03)]),
 ('Iron Will','Take 6% less Burning damage.','flame',[mod('burn_damage',-.06)])])
tier('survival',3,[
 ('Soul Mantle','Gain 5% maximum health and lose 4% maximum mana.','shield',[mod('hp',.05),mod('mp',-.04)]),
 ('Calm Waters','Gain 15% health regeneration after 10 seconds without taking damage.','leaf',[mod('health_regen',.15,unharmed=10)]),
 ('Last Stand','Take 6% less damage while already below 25% health. No resurrection or protection from a fatal triggering hit.','heart',[mod('damage_taken',-.06,hp_below=.25)])])
tier('survival',4,[
 ('Stoneheart','Gain 4 Defence with 3% less movement speed.','shield',[mod('defense_flat',4),mod('move_speed',-.03)]),
 ('Quiet Recovery','Gain 20% health regeneration outside combat.','leaf',[mod('health_regen',.20,out_combat=8)]),
 ('Mind Over Matter','Take 4% less damage while above 70% mana.','star',[mod('damage_taken',-.04,mp_above=.7)])])
tier('survival',5,[
 ('Hardened Soul','Take 10% less damage while already below 30% health, with 3% less damage dealt.','shield',[mod('damage_taken',-.10,hp_below=.3),mod('damage',-.03)]),
 ('Deep Roots','Gain 6% maximum health and 10% health regeneration, with 4% less fire rate.','leaf',[mod('hp',.06),mod('health_regen',.10),mod('fire_rate',-.04)]),
 ('Living Crystal','Gain 5 Defence while above 80% health and 15% mana regeneration while below 30% mana.','crystal',[mod('defense_flat',5,hp_above=.8),mod('mana_regen',.15,mp_below=.3)])])
tier('exploration',1,[
 ('Wayfarer','Gain 4% movement speed outside combat.','boot',[mod('move_speed',.04,out_combat=8)]),
 ('Travel Light','Gain 2% movement speed, with 2% less maximum health.','boot',[mod('move_speed',.02),mod('hp',-.02)]),
 ('Campfire Soul','Gain 10% mana regeneration outside combat.','flame',[mod('mana_regen',.10,out_combat=8)])])
tier('exploration',2,[
 ('Trail Rations','Gain 10% health regeneration outside combat.','leaf',[mod('health_regen',.10,out_combat=8)]),
 ('Ancient Wisdom','Gain 3% Account XP from gameplay. Does not multiply death bonuses.','book',[mod('account_xp',.03)]),
 ('Trail Forager','Gain 8% relative chance for personal consumable drops.','potion',[mod('consumable_chance',.08)])])
tier('exploration',3,[
 ('Long Stride','Gain 5% movement speed outside combat, with 3% less maximum mana.','boot',[mod('move_speed',.05,out_combat=8),mod('mp',-.03)]),
 ('Travelers Rest','Gain 15% health and mana regeneration outside combat.','leaf',[mod('health_regen',.15,out_combat=8),mod('mana_regen',.15,out_combat=8)]),
 ('Field Scholar','Gain 5% Account XP from gameplay, with 2% less damage.','book',[mod('account_xp',.05),mod('damage',-.02)])])
tier('exploration',4,[
 ('World Scholar','Gain 6% Account XP from gameplay.','book',[mod('account_xp',.06)]),
 ('Crystal Scholar','Gain 6% mana regeneration and 4% health regeneration while Blessed.','crystal',[mod('mana_regen',.06,blessed=True),mod('health_regen',.04,blessed=True)]),
 ('Expedition Spirit','Gain 4% movement speed while above 90% health.','boot',[mod('move_speed',.04,hp_above=.9)])])
tier('exploration',5,[
 ('Worldwalker','Gain 6% movement speed outside combat and 5% mana regeneration.','boot',[mod('move_speed',.06,out_combat=8),mod('mana_regen',.05)]),
 ('Ancient Attunement','Gain 4% relative equipment drop chance while Blessed, with 3% less damage.','crystal',[mod('equipment_chance',.04,blessed=True),mod('damage',-.03)]),
 ('Exiles Almanac','Gain 8% Account XP from gameplay and 12% health regeneration outside combat.','book',[mod('account_xp',.08),mod('health_regen',.12,out_combat=8)])])
tier('fortune',1,[
 ('Lucky Soul','Gain 4% relative personal graded equipment drop chance.','clover',[mod('equipment_chance',.04)]),
 ('Scavenger','Receive 5% more Dots from dismantling.','coin',[mod('dismantle',.05)]),
 ('Potion Finder','Gain 10% relative personal consumable drop chance.','potion',[mod('consumable_chance',.10)])])
tier('fortune',2,[
 ('Rare Discovery','Gain 5% relative personal Legendary drop chance.','eye',[mod('legendary_chance',.05)]),
 ('Egg Collector','Gain 10% relative pet egg drop chance. Eggs roll independently of equipment.','egg',[mod('egg_chance',.10)]),
 ('Soul Collector','Gain 5% Account XP from gameplay.','book',[mod('account_xp',.05)])])
tier('fortune',3,[
 ('Fortunes Favor','Gain a 10% chance to upgrade dropped personal graded equipment by one grade. Never changes special items or guaranteed rewards.','clover',[mod('grade_one',.10)]),
 ('Hunters Wager','Gain 8% relative personal graded equipment drop chance, but deal 3% less damage.','sword',[mod('equipment_chance',.08),mod('damage',-.03)]),
 ('Crystal Fortune','Gain 6% relative personal graded equipment drop chance while Blessed.','crystal',[mod('equipment_chance',.06,blessed=True)])])
tier('fortune',4,[
 ('Divine Favor','Gain 5% relative personal Divine drop chance.','star',[mod('divine_chance',.05)]),
 ('Golden Touch','Receive 10% more Dots from dismantling. Combined dismantling bonus is capped at 15%.','coin',[mod('dismantle',.10)]),
 ('Boss Hunter','Gain 5% relative personal graded equipment drop chance from bosses when dealing at least twice their loot participation threshold.','skull',[mod('equipment_chance',.05,boss=True,double_threshold=True)])])
tier('fortune',5,[
 ('Blessed by Fortune','Gain 8% relative personal graded equipment drop chance, with 3% less maximum health.','clover',[mod('equipment_chance',.08),mod('hp',-.03)]),
 ('Master of Grades','Dropped personal graded equipment has a 12% chance for +1 grade and a separate 3% chance for +2 instead. Maximum Grade 8.','crystal',[mod('grade_one',.12),mod('grade_two',.03)]),
 ('Rare Concord','Gain 5% relative Legendary and Divine drop chances. Each rarity is capped at +10% from Legacy.','star',[mod('legendary_chance',.05),mod('divine_chance',.05)])])
tier('void',1,[
 ('Void Blood','Gain 5% mana regeneration.','star',[mod('mana_regen',.05)]),
 ('Hollow Vessel','Gain 4% maximum mana, with 2% less maximum health.','crystal',[mod('mp',.04),mod('hp',-.02)]),
 ('Fading Presence','Gain 2% movement speed after 6 seconds without taking damage.','eye',[mod('move_speed',.02,unharmed=6)])])
tier('void',2,[
 ('Void Absorption','Gain 12% mana regeneration below 30% mana.','star',[mod('mana_regen',.12,mp_below=.3)]),
 ('Unstable Energy','Deal 4% more damage below 25% mana.','flame',[mod('damage',.04,mp_below=.25)]),
 ('Soul Balance','Gain 8% health regeneration above 75% mana.','heart',[mod('health_regen',.08,mp_above=.75)])])
tier('void',3,[
 ('Void Hunger','Deal 6% more damage below 30% mana, with 5% less mana regeneration.','flame',[mod('damage',.06,mp_below=.3),mod('mana_regen',-.05)]),
 ('Astral Reservoir','Gain 6% maximum mana and 5% mana regeneration, with 3% less maximum health.','crystal',[mod('mp',.06),mod('mana_regen',.05),mod('hp',-.03)]),
 ('Veil Runner','Gain 4% movement speed above 80% mana.','boot',[mod('move_speed',.04,mp_above=.8)])])
tier('void',4,[
 ('Soul Resonance','Gain 15% mana regeneration after 6 seconds unharmed.','star',[mod('mana_regen',.15,unharmed=6)]),
 ('Void Momentum','Gain 4% fire rate below 40% mana.','bow',[mod('fire_rate',.04,mp_below=.4)]),
 ('Unstable Power','Deal 5% more damage, with 4% less maximum health.','flame',[mod('damage',.05),mod('hp',-.04)])])
tier('void',5,[
 ('Void Ascendant','Deal 7% more damage below 25% mana and gain 12% mana regeneration above 75% mana.','crystal',[mod('damage',.07,mp_below=.25),mod('mana_regen',.12,mp_above=.75)]),
 ('Astral Harmony','Gain 5% fire rate and 5% movement speed above 85% health, with 4% less maximum mana.','star',[mod('fire_rate',.05,hp_above=.85),mod('move_speed',.05,hp_above=.85),mod('mp',-.04)]),
 ('Beyond the Veil','Gain 8% maximum mana and 15% health regeneration below 35% health, with 3% less damage.','eye',[mod('mp',.08),mod('health_regen',.15,hp_below=.35),mod('damage',-.03)])])
# Approved active abilities replace one passive choice in each appropriate tier.
for branch, old, name, description, ability in [
 ('combat','combat_measured_force','Battle Focus','Activate to gain 15% fire rate for 10 seconds. Cooldown: 25 seconds.','battle_focus'),
 ('survival','survival_soul_mantle','Purification','Activate to remove one removable harmful status effect. Does not remove boss mechanics or blessing costs. Cooldown: 20 seconds.','purification'),
 ('exploration','exploration_long_stride','Phantom Trail','Activate for 20% movement speed for up to 12 seconds outside combat. Attacking or taking damage ends it. Cooldown: 20 seconds.','phantom_trail'),
 ('void','void_void_hunger','Void Step','Unlock a separate forward dash on Shift. Travel up to 6 metres using collision checks. Costs 100 MP with no cooldown. No invulnerability.','dash')]:
 node=next(n for n in nodes if n['id']==old)
 node.update(id=branch+'_'+name.lower().replace(' ','_'),name=name,description=description,modifiers=[],ability=ability)
node=next(n for n in nodes if n['id']=='void_void_ascendant')
node['description']='Your Void Step travels up to 9 metres for 100 MP with no cooldown. Also gain 8% mana regeneration. Requires the Void Step choice at Tier III.'
node['requires']='void_void_step'
node['modifiers']=[mod('mana_regen',.08)]
# Weight points are design budgets, not a random stat generator. Each reviewed
# offer has exactly the same total on each side. Values remain explicit.
blessings=[]
def b(id,name,lore,bad,good):
 blessings.append(dict(id=id,name=name,lore=lore,bad=[dict(text=t,weight=w,**m) for t,w,m in bad],good=[dict(text=t,weight=w,**m) for t,w,m in good]))
b('blood_pact','Blood Pact','The crystal asks for blood, and promises power.',
 [('12% less maximum health',4,mod('hp',-.12)),('6% less Defence',2,mod('defense',-.06))],
 [('10% more damage',5,mod('damage',.10)),('4% more fire rate',1,mod('fire_rate',.04))])
b('fleetfoot','The Wandering Star','Light feet carry a fragile soul.',
 [('20% less Dexterity',4,mod('dexterity',-.20)),('15% less Magic',3,mod('magic',-.15))],
 [('12% more movement speed',4,mod('move_speed',.12)),('10% more equipment drop chance',2,mod('equipment_chance',.10)),('+3 Defence',1,mod('defense_flat',3))])
b('gilded_burden','Gilded Burden','A heavy price for a glimmer of gold.',
 [('8% less movement speed',4,mod('move_speed',-.08)),('10% less damage',3,mod('damage',-.10))],
 [('50% more graded equipment drop chance',7,mod('equipment_chance',.50))])
b('glass_oracle','Glass Oracle','See the future through a fragile lens.',
 [('18% less maximum health',6,mod('hp',-.18))],
 [('8% more fire rate',2,mod('fire_rate',.08)),('15% chance for +1 personal equipment grade',3,mod('grade_one',.15)),('8% more mana regeneration',1,mod('mana_regen',.08))])
b('stone_covenant','Stone Covenant','Stand firm, even as the road grows longer.',
 [('7% less movement speed',4,mod('move_speed',-.07)),('8% less fire rate',2,mod('fire_rate',-.08))],
 [('+8 Defence',3,mod('defense_flat',8)),('9% more maximum health',3,mod('hp',.09))])
b('hollow_flame','Hollow Flame','Spend the reservoir. Feed the flame.',
 [('15% less maximum mana',3,mod('mp',-.15)),('20% less mana regeneration',3,mod('mana_regen',-.20))],
 [('10% more damage below 40% mana',4,mod('damage',.10,mp_below=.4)),('6% more movement speed',2,mod('move_speed',.06))])
b('scholars_tithe','The Scholars Tithe','Knowledge carries its own scars.',
 [('8% less damage',3,mod('damage',-.08)),('6% less maximum health',2,mod('hp',-.06))],
 [('15% more Account XP from gameplay',3,mod('account_xp',.15)),('15% more health regeneration',2,mod('health_regen',.15))])
b('crystal_nest','Crystal Nest','Keep a gentler treasure at a greater cost.',
 [('10% less maximum health',3,mod('hp',-.10)),('4% less fire rate',1,mod('fire_rate',-.04))],
 [('20% more pet egg drop chance',2,mod('egg_chance',.20)),('15% more personal consumable drop chance',1,mod('consumable_chance',.15)),('8% more health regeneration',1,mod('health_regen',.08))])
b('starforged','Starforged Oath','The stars sharpen what the void leaves behind.',
 [('12% less damage',4,mod('damage',-.12)),('6% less maximum mana',1,mod('mp',-.06))],
 [('18% chance for +1 personal equipment grade',3,mod('grade_one',.18)),('4% chance for +2 personal equipment grades instead',2,mod('grade_two',.04))])
b('quiet_moon','Quiet Moon','The quiet rewards those who can keep it.',
 [('10% less fire rate',3,mod('fire_rate',-.10))],
 [('25% more health regeneration after 8 seconds unharmed',2,mod('health_regen',.25,unharmed=8)),('8% more maximum mana',1,mod('mp',.08))])
catalog=dict(version=1,milestones=list(range(2,51,2)),costs=[1,1,2,2,3],maximum=25,
 branches=branches,nodes=nodes,blessings=blessings,window_seconds=7200,
 abilities=dict(battle_focus=dict(name='Battle Focus',icon='sword',cooldown=25,duration=10,modifiers=[mod('fire_rate',.15)]),
 purification=dict(name='Purification',icon='leaf',cooldown=20,duration=0,modifiers=[]),
 phantom_trail=dict(name='Phantom Trail',icon='boot',cooldown=20,duration=12,modifiers=[mod('move_speed',.20)]),
 dash=dict(name='Void Step',icon='crystal',cooldown=0,duration=.24,mana_cost=100,distance=6.0,ascended_distance=9.0,modifiers=[])),
 legacy_caps=dict(equipment_chance=.20,legendary_chance=.10,divine_chance=.10,egg_chance=.20,dismantle=.15,account_xp=.25,move_speed=.20,damage=.25,fire_rate=.20),
 total_caps=dict(hp=.35,mp=.40,health_regen=1.0,mana_regen=1.0,defense_flat=20.0,equipment_chance=1.0,legendary_chance=.25,divine_chance=.25,egg_chance=.50,consumable_chance=.50,dismantle=.15,grade_one=.50,grade_two=.10,move_speed=.30,damage=.35,fire_rate=.30,account_xp=.50))
for offer in blessings:
 assert sum(v['weight'] for v in offer['bad'])==sum(v['weight'] for v in offer['good'])
assert len(nodes)==75
text=json.dumps(catalog,indent=2,ensure_ascii=True)+'\n'
(ROOT/'scripts/progression/catalog.json').write_text(text)
account=ROOT.parent/'void_of_exile_account/server/legacy_catalog.json'
account.write_text(text)
print(f'Wrote {len(nodes)} perks, {len(blessings)} balanced offers, two identical catalogues.')
