use super::*;

pub(super) const ENDLESS_DECK_LIMIT: usize = 18;

#[derive(Clone)]
pub(super) struct Site {
    terrain: DescentTerrain,
    formation: Vec<(u8, u8)>,
    pattern: u8,
}

impl Site {
    fn title(&self, node: DescentNode) -> &'static str {
        use DescentNode::*;
        use DescentTerrain::*;
        match (node, self.terrain) {
            (Camp, _) => "维修台",
            (Vault, _) => "封存库",
            (Warden, Furnace) => "铸炉司闸",
            (Warden, Current) => "潮轨司闸",
            (Warden, Crystal) => "晶穴司闸",
            (Warden, Plain) => "无面司闸",
            (Elite, Furnace) => "熔铁警戒线",
            (Elite, Current) => "磁轨护送队",
            (Elite, Crystal) => "碎晶守阵",
            (Elite, Plain) => "盾钟夹击",
            (_, Furnace) => "熔脉炉廊",
            (_, Current) => "逆流岔轨",
            (_, Crystal) => "鸣晶断层",
            (_, Plain) => "断栈深井",
        }
    }
}

pub(super) fn restore(
    seed: u32,
    kit: u8,
    echo: DescentEcho,
    checkpoint: DescentCheckpoint,
) -> Option<Descent> {
    let DescentCheckpoint {
        sector,
        hp,
        deck,
        relics,
        wins,
        echo_uses,
    } = checkpoint;
    let max_hp = MAX_HP + if relics.contains(&4) { 6 } else { 0 };
    if kit > 1
        || sector < 2
        || !(1..=max_hp).contains(&hp)
        || !(7..=ENDLESS_DECK_LIMIT).contains(&deck.len())
        || deck.iter().any(|card| card & 127 >= 18)
        || relics.len() > RELICS.len()
        || relics
            .iter()
            .enumerate()
            .any(|(i, &id)| usize::from(id) >= RELICS.len() || relics[..i].contains(&id))
    {
        return None;
    }
    let mut game = new_descent_with_echo(seed, kit, echo);
    game.view.max_hp = max_hp;
    game.view.hp = hp;
    game.view.deck = deck;
    game.view.relics = relics;
    game.view.wins = wins;
    game.view.echo_uses = echo_uses;
    game.open_sector(sector);
    Some(game)
}

impl Descent {
    pub(super) fn open_sector(&mut self, sector: u32) {
        use DescentNode::*;
        self.view.sector = sector;
        self.view.phase = DescentPhase::Route;
        self.view.row = 0;
        self.view.path.clear();
        self.view.route.clear();
        self.view.route_names.clear();
        self.view.hand.clear();
        self.view.draft.clear();
        self.view.steps.clear();
        self.view.events.clear();
        self.view.enemies.clear();
        self.view.vents.clear();
        self.view.wave.clear();
        self.view.guard = 0;
        self.view.energy = 0;
        self.view.round = 0;
        self.view.gate_a = NEVER;
        self.view.gate_b = NEVER;
        self.view.hold = NEVER;
        self.view.echo_enemy = NEVER;
        self.view.echo_cell = NEVER;
        self.view.echo_spent = false;
        self.view.refund = false;
        self.view.charge = 0;
        self.view.terrain = DescentTerrain::Plain;
        self.draw.clear();
        self.discard.clear();
        self.sites.clear();

        // Mix the sector into the seed so a checkpoint regenerates the same route.
        let mut seed = self.view.seed ^ sector.wrapping_mul(0x9e37_79b9);
        seed = (seed ^ (seed >> 16)).wrapping_mul(0x7feb_352d);
        seed = (seed ^ (seed >> 15)).wrapping_mul(0x846c_a68b);
        self.rng = (seed ^ (seed >> 16)).max(1);

        for (row, mut nodes) in [
            [Patrol, Patrol, if sector == 1 { Patrol } else { Elite }],
            [Patrol, Elite, Vault],
            [Camp, Patrol, Elite],
            [Camp, Camp, Vault],
            [Warden, Warden, Warden],
        ]
        .into_iter()
        .enumerate()
        {
            self.shuffle(&mut nodes);
            for node in nodes {
                let site = self.generate_site(node, row == 0 && sector == 1);
                self.view.route.push(node);
                self.view.route_names.push(site.title(node).into());
                self.sites.push(site);
            }
        }
    }

    fn generate_site(&mut self, node: DescentNode, opening: bool) -> Site {
        use DescentNode::*;
        use DescentTerrain::*;
        let pattern = self.random(12) as u8;
        let terrain = if node == Warden {
            let rotation = self
                .view
                .seed
                .rotate_left(11)
                .wrapping_add(self.view.sector);
            [Plain, Furnace, Current, Crystal][(rotation % 4) as usize]
        } else if opening {
            Plain
        } else {
            [Plain, Furnace, Current, Crystal][self.random(4)]
        };
        let mut front = [3, 4, 5, 6, 7, 8];
        let mut rear = [9, 10, 11];
        self.shuffle(&mut front);
        self.shuffle(&mut rear);
        let formation = match node {
            Camp | Vault => vec![],
            Warden => vec![
                (5, front[0]),
                (pattern % 5, front[1]),
                (1 + pattern % 3, rear[0]),
            ],
            Elite => vec![
                (2, front[0]),
                (pattern % 5, front[1]),
                ([1, 3, 4][self.random(3)], rear[0]),
            ],
            Patrol if opening => vec![(0, front[0]), (1, rear[0])],
            Patrol => {
                let mut foes = vec![
                    (pattern % 5, front[0]),
                    ([1, 3, 4][self.random(3)], rear[0]),
                ];
                if pattern.is_multiple_of(2) {
                    foes.push(([0, 2, 4][self.random(3)], front[1]));
                }
                foes
            }
        };
        Site {
            terrain,
            formation,
            pattern,
        }
    }

    fn site(&self, lane: u8) -> &Site {
        &self.sites[usize::from(self.view.row * LANES + lane)]
    }

    pub(super) fn spawn_site(&mut self, lane: u8) {
        let site = self.site(lane).clone();
        self.view.wave = site.title(self.current_node()).into();
        self.view.terrain = site.terrain;
        let hp_bonus = (self.view.sector - 1).min(6) as u8 + self.view.row / 2;
        for (kind, cell) in site.formation {
            self.spawn(kind, cell, hp_bonus);
        }
        if self.current_node() == DescentNode::Warden {
            self.view.enemies[0].name = self.view.wave.clone();
        }
    }

    pub(super) fn mark_terrain(&mut self) {
        if self.view.terrain == DescentTerrain::Plain {
            return;
        }
        let pattern = self
            .site(*self.view.path.last().expect("active site"))
            .pattern;
        let lane = (pattern + self.view.round) % LANES;
        let other = (lane + 1 + pattern % 2) % LANES;
        self.view.vents.extend([3 + lane, 6 + other]);
    }

    pub(super) fn trigger_terrain(&mut self) {
        let targets: Vec<_> = self
            .view
            .vents
            .iter()
            .filter_map(|&cell| self.occupant(cell))
            .collect();
        for id in targets {
            match self.view.terrain {
                DescentTerrain::Furnace => self.deal(id, 4, "熔脉喷发"),
                DescentTerrain::Current => {
                    self.slide(id, -1, 1, false);
                    self.note("逆流 · 标记格牵引向入口");
                }
                DescentTerrain::Crystal => {
                    self.strip_guard(id);
                    if let Some(foe) = self.find_mut(id) {
                        foe.exposed = true;
                    }
                    self.deal(id, 2, "鸣晶破甲");
                }
                DescentTerrain::Plain => {}
            }
        }
    }

    pub(super) fn in_blast(&self, cell: u8) -> bool {
        [self.view.gate_a, self.view.gate_b]
            .into_iter()
            .any(|gate| {
                (cell / LANES).abs_diff(gate / LANES) + (cell % LANES).abs_diff(gate % LANES) <= 1
            })
    }

    pub(super) fn overload(&mut self) {
        let targets: Vec<_> = self
            .view
            .enemies
            .iter()
            .filter(|enemy| self.in_blast(enemy.cell))
            .map(|enemy| enemy.id)
            .collect();
        self.view.charge = 0;
        self.view.gate_a = NEVER;
        self.view.gate_b = NEVER;
        self.note("裂门过载 · 双门引爆");
        for id in targets {
            self.deal(id, 6, "裂门过载");
        }
        self.clean_up();
    }
}

pub(super) fn warden_intent(
    terrain: DescentTerrain,
    rank: u8,
    round: u8,
    hp: u8,
) -> (DescentIntent, u8, u8) {
    use DescentIntent::*;
    use DescentTerrain::*;
    match (terrain, round % 3) {
        (Furnace, 1) => (March, 2, 0),
        (Furnace, 2) => (Attack, 9, 2),
        (Current, 1) => (March, 3, 0),
        (Current, 2) if rank <= 1 => (Attack, 10, 1),
        (Current, 2) => (March, 2, 0),
        (Crystal, 1) => (Fortify, 5, 0),
        (Crystal, 2) if hp > 17 => (Summon, 0, 0),
        (Crystal, 2) => (Sweep, 7, 3),
        _ => catalog::intent(5, rank, round, hp),
    }
}
