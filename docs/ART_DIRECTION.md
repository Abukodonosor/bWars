# Art direction (from the user)

Tone: big ALIEN WARRIOR BUGS, like the giant insects of sci-fi (swarm warriors, armoured arachnid
soldiers), not cute garden bugs. They are fighters: heavy chitin armor, spikes, huge mandibles,
glowing eyes and sacs, war-paint markings, scars. Think monsters that look like they fight in wars.

Scale feel: the world is a giant world of bugs. The camera sees small ant-like and larger beetle-like
warriors next to each other, so size classes must be very readable: tiny workers, mid soldiers,
large beetles and capital monsters towering over the rest (like small people next to giants).
Nature stays visible (leaves, roots, mushrooms, mud, stones) but scaled so bugs feel huge.

Elemental upgrades are VISIBLE on the body (the evolution aspects: fire, water, earth, metal):
- Metal: riveted steel plates, bolts, polished blades on mandibles, specular edges, rust patches
  on aged units.
- Fire: cracked magma-lit shell, ember glow in cracks, smoke wisps, orange flame at mandibles.
- Water: wet glossy shell, blue-green sheen, droplets, fins or bubbles, mist.
- Earth: stone plates, moss and dirt crust, boulder shoulders, dust when stepping.
- Hybrids mix the looks (Lava, Steam, Mud, Molten, Rust, Iron Colossus).
Each evolution step adds a visible part (armor plate, spike, claw, sac), so a veteran looks like a veteran.

Palette: darker, grittier and more contrasty than before, strong faction colours (red ants ember
red, yellow ants sulphur gold, spiders violet and bone, centipedes sickly green and rust),
with team-colour accents. Avoid flat single-colour scenes: keep ground and units separable.
Lighting: dramatic, rim light, glowing eyes, night with moonlight blue and bioluminescent accents.
Animation: aggressive, heavy and quick, exaggerated attacks (see attack animation notes).

## Reference image (user): the alien bug look
A dark alien scorpion-spider: bronze and olive chitin, a big armoured head with a wide toothed maw,
bony forelimbs like pincers, long thin jointed legs with spines, a segmented spiked neck or tail with
a flared hood, moody low-key light with a warm rim. Every bug should read like this: armoured,
spiny, glossy, aggressive, with unique silhouette per role. Roles are visible on the body: acid
spreaders have dripping acid sacs, healers a soft glowing sac, fire droppers a flame sac, oil and
mud throwers heavy dark sacs, big tank bugs huge plated heads (they taunt).

Implemented (ants and spiders): `client/scripts/models/alien_parts.gd` adds the helmet, toothed maw,
spiked hood, abdomen spikes and role sacs to every ant and spider; `alien_roles.gd` says which unit
wears which role part (acid, heal, fire, oil, mud sac; tank head with horns). Default palettes are
bronze and olive with glossier chitin (insect_builder `_chitin`).
