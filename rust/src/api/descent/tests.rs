use super::*;

#[test]
fn tactical_drills_use_the_same_warp_echo_and_enemy_turn_rules() {
    let mut charge = new_descent_drill(0);
    assert!(charge.apply(DescentCommand::Play, 0, 1));
    assert!(charge.apply(DescentCommand::Play, 0, 6));
    assert!(charge.apply(DescentCommand::Play, 0, 4));
    assert!(charge.view.refund);
    assert_eq!(charge.view.energy, 3);
    assert_eq!(charge.view.enemies[0].cell, 6);

    let mut sweep = new_descent_drill(1);
    assert_eq!(sweep.view.hand, [1]);
    assert!(sweep.apply(DescentCommand::Play, 0, 4));
    assert_eq!(sweep.view.enemies[0].cell, 8);
    assert!(sweep.apply(DescentCommand::Echo, NEVER, NEVER));
    assert!(sweep.view.phase == DescentPhase::Draft);
    assert!(sweep.view.enemies.is_empty());

    let mut ward = new_descent_drill(2);
    assert_eq!(ward.view.hand, [4]);
    assert!(ward.apply(DescentCommand::Play, 0, 1));
    let unguarded = ward.preview(DescentCommand::Pass, NEVER, NEVER).unwrap();
    assert!(unguarded.hp < ward.view.hp);
    assert!(ward.apply(DescentCommand::Echo, NEVER, NEVER));
    assert!(ward.apply(DescentCommand::Pass, NEVER, NEVER));
    assert_eq!(ward.view.round, 2);
    assert_eq!(ward.view.hp, MAX_HP);

    let mut collision = new_descent_drill(3);
    let preview = collision.preview(DescentCommand::Play, 0, 4).unwrap();
    assert!(preview.enemies.is_empty());
    assert_eq!(collision.view.enemies.len(), 2);
    assert!(collision.apply(DescentCommand::Play, 0, 4));
    assert!(collision.view.phase == DescentPhase::Draft);
    assert_eq!(collision.view.events, preview.events);
    assert!(collision.view.refund);
    assert_eq!(collision.view.echo_cell, NEVER);
}
use std::collections::HashSet;
use DescentCommand as Action;

fn entry() -> Descent {
    let mut game = new_descent(42, 0);
    assert!(game.apply(Action::Travel, 1, NEVER));
    game
}

#[test]
fn portal_preview_matches_play_and_improves_the_enemy_phase() {
    let mut game = entry();
    assert!(game.apply(Action::Play, 0, 1));
    assert!(game.apply(Action::Play, 0, 6));
    let predicted = game.preview(Action::Play, 0, 4).unwrap();
    assert_eq!(game.find(0).unwrap().cell, 4);
    assert_eq!(predicted.enemies[0].cell, 6);
    assert_eq!(predicted.enemies[0].hp, 5);
    assert_eq!(predicted.energy, 3);
    assert!(game.apply(Action::Play, 0, 4));
    assert_eq!(game.view.events, predicted.events);
    assert_eq!(game.view.energy, predicted.energy);
    assert!(game.apply(Action::Pass, NEVER, NEVER));
    assert_eq!(game.find(0).unwrap().cell, 3);
}

#[test]
fn enemy_march_through_a_portal_leaves_an_opening_for_the_next_hand() {
    let mut game = entry();
    assert!(game.apply(Action::Play, 0, 1));
    assert!(game.apply(Action::Play, 0, 7));
    assert!(game.apply(Action::Pass, NEVER, NEVER));
    assert_eq!(game.find(0).unwrap().cell, 7);
    assert_eq!(game.find(0).unwrap().hp, 7);
    assert!(game.find(0).unwrap().exposed);
    assert!(!game.view.refund);
    game.view.hand = vec![11];
    assert!(game.apply(Action::Play, 0, 7));
    assert!(game.find(0).is_none());
}

#[test]
fn exit_collision_hits_both_enemies_and_only_refunds_once() {
    let mut game = entry();
    game.view.gate_a = 1;
    game.view.gate_b = 8;
    game.view.enemies[1].cell = 8;
    game.slide(0, -1, 1, true);
    assert_eq!((game.find(0).unwrap().hp, game.find(1).unwrap().hp), (6, 7));
    assert_eq!(game.view.energy, 4);
    game.slide(0, 1, 1, true);
    game.slide(0, -1, 1, true);
    assert_eq!((game.find(0).unwrap().hp, game.find(1).unwrap().hp), (3, 4));
    assert_eq!(game.view.energy, 4);
    assert_eq!(game.view.echo_cell, NEVER);
}

fn charged(echo: DescentEcho) -> Descent {
    let mut game = new_descent_with_echo(42, 0, echo);
    for (command, argument, target) in [
        (Action::Travel, 1, NEVER),
        (Action::Play, 0, 1),
        (Action::Play, 0, 6),
        (Action::Play, 0, 4),
    ] {
        assert!(game.apply(command, argument, target));
    }
    game
}

#[test]
fn echo_sweeps_the_original_lane_and_previews_the_return_to_attack_range() {
    let mut game = charged(DescentEcho::Sweep);
    game.view.enemies[0].intent = DescentIntent::Attack;
    game.view.enemies[0].power = 5;
    game.view.enemies[1].cell = 7;
    assert_eq!(game.view.echo_cell, 1);
    assert_eq!(game.preview(Action::Pass, NEVER, NEVER).unwrap().hp, 36);
    let response = game.preview_response(Action::Echo, NEVER, NEVER).unwrap();
    let forecast = game.preview(Action::Echo, NEVER, NEVER).unwrap();
    assert_eq!(response.hp, 31);
    assert_eq!(forecast.enemies[0].cell, 1);
    assert_eq!(forecast.enemies[0].hp, 2);
    assert_eq!(forecast.enemies[1].hp, 7);
    assert_eq!(forecast.energy, 2);
    assert_eq!(game.view.echo_uses, 0);
    assert_eq!(game.find(0).unwrap().cell, 6);
    assert!(game.apply(Action::Echo, NEVER, NEVER));
    assert_eq!(game.view.events, forecast.events);
    assert_eq!(game.view.echo_uses, 1);
    assert!(!game.apply(Action::Echo, NEVER, NEVER));
    assert!(game.apply(Action::Pass, NEVER, NEVER));
    assert_eq!(game.view.hp, response.hp);
    assert!(!game.view.echo_spent);
    assert_eq!(game.view.echo_cell, NEVER);
}

#[test]
fn echo_modules_apply_to_blocked_landings_and_a_destroyed_mark_cannot_be_used() {
    for (echo, guard, incoming_hp, blocking_hp) in [
        (DescentEcho::Sweep, 0, 4, 9),
        (DescentEcho::Break, 0, 1, 6),
        (DescentEcho::Ward, 5, 4, 9),
    ] {
        let mut game = charged(echo);
        game.view.enemies[1].cell = 1;
        for enemy in &mut game.view.enemies {
            enemy.guard = 3;
        }
        game.view.energy = 0;
        assert!(!game.apply(Action::Echo, NEVER, NEVER));
        game.view.energy = 1;
        assert!(game.apply(Action::Echo, NEVER, NEVER));
        assert_eq!(game.view.guard, guard);
        assert_eq!(game.find(0).unwrap().hp, incoming_hp);
        assert_eq!(game.find(1).unwrap().hp, blocking_hp);
        assert_eq!(game.find(0).unwrap().cell, 6);
        assert!(game.view.steps.is_empty());
    }
    let mut game = charged(DescentEcho::Ward);
    game.view.hand = vec![11];
    assert!(game.apply(Action::Play, 0, 6));
    assert!(game.view.echo_spent);
    assert!(!game.apply(Action::Echo, NEVER, NEVER));
}

#[test]
fn movement_and_interrupt_change_forecast_and_holding_preserves_a_card() {
    let mut game = entry();
    game.view.enemies[0].cell = 1;
    game.view.enemies[0].intent = DescentIntent::Attack;
    game.view.enemies[0].power = 5;
    assert_eq!(game.preview(Action::Pass, NEVER, NEVER).unwrap().hp, 31);
    assert!(game.apply(Action::Play, 3, 1));
    assert_eq!(game.preview(Action::Pass, NEVER, NEVER).unwrap().hp, 36);
    assert!(game.apply(Action::Hold, 1, NEVER));
    assert!(!game.apply(Action::Play, 0, 4));
    assert!(game.apply(Action::Play, 0, 0));
    assert_eq!(game.view.hold, 0);
    assert!(game.apply(Action::Pass, NEVER, NEVER));
    assert_eq!(game.view.hand[0], 0);
}

#[test]
fn route_and_camp_actions_are_deterministic_and_reject_unconnected_nodes() {
    let mut game = new_descent(2369, 1);
    let route = game.view.route.clone();
    assert!(game.apply(Action::Travel, 0, NEVER));
    game.view.phase = DescentPhase::Draft;
    assert!(game.apply(Action::Draft, NEVER, NEVER));
    assert!(!game.apply(Action::Travel, 2, NEVER));
    game.view.phase = DescentPhase::Camp;
    assert!(game.apply(Action::Temper, 0, NEVER));
    assert_eq!(game.view.deck[0], 128);
    assert_eq!(game.view.row, 2);
    assert_eq!(new_descent(2369, 1).view.route, route);
}

#[test]
fn vents_damage_enemies_that_finish_their_march_on_a_warned_cell() {
    let mut game = entry();
    game.view.row = 3;
    game.view.path = vec![1, 1, 1, 1];
    game.view.enemies.truncate(1);
    game.view.enemies[0].cell = 6;
    game.view.vents = vec![3, 8];
    let forecast = game.preview(Action::Pass, NEVER, NEVER).unwrap();
    assert_eq!(forecast.enemies[0].cell, 3);
    assert_eq!(forecast.enemies[0].hp, 5);
    assert_eq!(game.view.vents, vec![3, 8]);
    assert!(forecast
        .events
        .iter()
        .any(|event| event.starts_with("炉口喷发")));
    assert!(game.apply(Action::Pass, NEVER, NEVER));
    assert_eq!(game.view.events, forecast.events);
    assert_eq!(game.view.vents, vec![3, 7]);
}

#[test]
fn endless_overload_previews_area_damage_without_double_hitting() {
    let mut game = new_endless_descent(42, 0, DescentEcho::Sweep);
    assert!(game.apply(Action::Travel, 1, NEVER));
    game.view.enemies.clear();
    game.next_enemy = 0;
    game.spawn(0, 1, 5);
    game.spawn(1, 7, 5);
    game.spawn(2, 11, 5);
    game.view.gate_a = 1;
    game.view.gate_b = 7;

    assert!(game.flux(0, 1, true));
    assert_eq!(game.view.charge, 1);
    assert!(!game.apply(Action::Overload, NEVER, NEVER));
    assert!(game.flux(0, 1, true));
    assert_eq!(game.view.charge, 2);
    game.view.enemies[0].cell = 4;
    let expected = game.preview(Action::Overload, NEVER, NEVER).unwrap();
    assert_eq!(expected.enemies[0].hp, 2);
    assert_eq!(expected.enemies[1].hp, 3);
    assert_eq!(expected.enemies[2].hp, game.view.enemies[2].hp);
    assert_eq!(game.view.gate_a, 1);
    assert!(game.apply(Action::Overload, NEVER, NEVER));
    assert_eq!(game.view.events, expected.events);
    assert_eq!(
        (game.view.gate_a, game.view.gate_b, game.view.charge),
        (NEVER, NEVER, 0)
    );
}

#[test]
fn endless_boss_loot_keeps_the_deck_and_rebuilds_the_next_area_from_checkpoint() {
    let mut game = new_endless_descent(886, 1, DescentEcho::Ward);
    let mut seen = HashSet::new();
    for sector in 1..=20 {
        let route = game.view.route_names.clone();
        let mut formations = Vec::new();
        for lane in 0..3 {
            let site = game.preview(Action::Travel, lane, NEVER).unwrap();
            formations.push(
                site.enemies
                    .iter()
                    .map(|e| (e.kind, e.cell))
                    .collect::<Vec<_>>(),
            );
        }
        assert!(seen.insert((route, formations)));
        game.view.row = 4;
        game.view.path = vec![1; 4];
        assert!(!game.apply(Action::Travel, 0, NEVER));
        assert!(game.apply(Action::Travel, 1, NEVER));
        assert_eq!(game.view.enemies[0].kind, 5);
        game.view.hp = 13;
        game.view.enemies.clear();
        game.clean_up();
        assert!(game.view.phase == DescentPhase::Draft);
        assert!(game.view.draft.iter().all(|&card| card >= 128));
        game.view.deck.resize(ENDLESS_DECK_LIMIT, 4);
        assert!(!game.apply(Action::Draft, 0, NEVER));
        assert!(game.apply(Action::Draft, 0, 17));
        assert_eq!(game.view.deck.len(), ENDLESS_DECK_LIMIT);
        assert!(game.view.deck[17] >= 128);
        if game.view.phase == DescentPhase::Relic {
            assert!(game.apply(Action::Relic, 0, NEVER));
        }
        assert_eq!(game.view.sector, sector + 1);
        assert_eq!(game.view.row, 0);
        assert_eq!(game.view.wins, sector);

        let resumed = restore_endless_descent(
            game.view.seed,
            game.view.kit,
            game.view.echo,
            DescentCheckpoint {
                sector: game.view.sector,
                hp: game.view.hp,
                deck: game.view.deck.clone(),
                relics: game.view.relics.clone(),
                wins: game.view.wins,
                echo_uses: game.view.echo_uses,
            },
        )
        .unwrap();
        let a = game.preview(Action::Travel, 1, NEVER).unwrap();
        let b = resumed.preview(Action::Travel, 1, NEVER).unwrap();
        assert_eq!(a.route_names, b.route_names);
        assert_eq!(a.hand, b.hand);
        assert_eq!(a.hp, b.hp);
        assert_eq!(a.terrain, b.terrain);
        assert_eq!(a.vents, b.vents);
    }
}

#[test]
fn endless_terrain_moves_through_gates_and_exposes_after_stripping_guard() {
    let mut game = new_endless_descent(88, 0, DescentEcho::Break);
    assert!(game.apply(Action::Travel, 1, NEVER));
    game.view.enemies.truncate(1);
    game.view.enemies[0].cell = 6;
    game.view.enemies[0].hp = 9;
    game.view.terrain = DescentTerrain::Current;
    game.view.vents = vec![6, 8];
    game.view.gate_a = 3;
    game.view.gate_b = 8;
    game.trigger_terrain();
    assert_eq!(game.view.enemies[0].cell, 8);
    assert_eq!(game.view.enemies[0].hp, 7);
    assert_eq!(game.view.charge, 0);
    game.view.enemies[0].guard = 8;
    game.view.terrain = DescentTerrain::Crystal;
    game.trigger_terrain();
    let foe = &game.view.enemies[0];
    assert_eq!((foe.guard, foe.hp, foe.exposed), (0, 5, true));
}

fn board_value(game: &Descent) -> i32 {
    let view = &game.view;
    let enemies = view
        .enemies
        .iter()
        .map(|enemy| {
            18 + i32::from(enemy.hp) * 4
                + i32::from(enemy.guard)
                + i32::from(3 - enemy.cell / LANES) * if enemy.kind == 1 { 2 } else { 4 }
        })
        .sum::<i32>();
    16 * i32::from(view.hp) - enemies
        + if view.gate_b != NEVER
            && view.enemies.iter().any(|e| {
                e.cell.abs_diff(view.gate_a) == LANES || e.cell.abs_diff(view.gate_b) == LANES
            })
        {
            5
        } else {
            0
        }
        + if view.phase == DescentPhase::Lost {
            -10000
        } else {
            0
        }
}

fn play_round(game: &Descent) -> Descent {
    let mut beam = vec![game.clone()];
    let mut best = None;
    // Evaluate all legal targets, using a small beam to retain setup moves with no immediate damage.
    for _ in 0..8 {
        let mut options = Vec::new();
        let mut seen = HashSet::new();
        for state in beam {
            let mut passed = state.clone();
            if passed.view.phase == DescentPhase::Fight {
                passed.apply(Action::Pass, NEVER, NEVER);
            }
            let value = board_value(&passed);
            if best.as_ref().is_none_or(|(score, _)| value > *score) {
                best = Some((value, passed));
            }
            let actions = (0..state.view.hand.len() as u8)
                .flat_map(|slot| {
                    state
                        .targets(slot)
                        .into_iter()
                        .map(move |target| (Action::Play, slot, target))
                })
                .chain([
                    (Action::Echo, NEVER, NEVER),
                    (Action::Overload, NEVER, NEVER),
                ]);
            for (command, slot, target) in actions {
                let mut attempt = state.clone();
                if !attempt.apply(command, slot, target) {
                    continue;
                }
                let view = &attempt.view;
                let enemies = view
                    .enemies
                    .iter()
                    .map(|enemy| {
                        (
                            enemy.id,
                            enemy.cell,
                            enemy.hp,
                            enemy.guard,
                            enemy.power,
                            enemy.staggered,
                            enemy.exposed,
                        )
                    })
                    .collect::<Vec<_>>();
                if seen.insert((
                    view.hand.clone(),
                    attempt.draw.clone(),
                    attempt.discard.clone(),
                    view.gate_a,
                    view.gate_b,
                    view.energy,
                    view.guard,
                    view.refund,
                    (view.echo_enemy, view.echo_cell, view.echo_spent),
                    enemies,
                )) {
                    let score = board_value(&attempt)
                        + i32::from(view.energy) * 6
                        + i32::from(view.guard.min(10)) * 2;
                    options.push((score, attempt));
                }
            }
        }
        if options.is_empty() {
            break;
        }
        options.sort_by_key(|(value, _)| std::cmp::Reverse(*value));
        beam = options
            .into_iter()
            .take(18)
            .map(|(_, attempt)| attempt)
            .collect();
    }
    best.unwrap().1
}

#[test]
fn seeded_endless_run_can_fight_through_two_wardens() {
    let mut game = new_endless_descent(42, 0, DescentEcho::Sweep);
    while game.view.sector < 3 {
        match game.view.phase {
            DescentPhase::Route => {
                let lane = (0..LANES)
                    .filter_map(|lane| game.preview(Action::Travel, lane, NEVER).map(|v| (lane, v)))
                    .max_by_key(|(_, next)| match next.phase {
                        DescentPhase::Camp => 10,
                        DescentPhase::Relic => 9,
                        _ => 8 - next.enemies.len(),
                    })
                    .unwrap()
                    .0;
                assert!(game.apply(Action::Travel, lane, NEVER));
            }
            DescentPhase::Fight => game = play_round(&game),
            DescentPhase::Draft => {
                let pick = game
                    .view
                    .draft
                    .iter()
                    .position(|card| [5, 11, 16].contains(&(card & 127)));
                assert!(game.apply(Action::Draft, pick.map_or(NEVER, |i| i as u8), NEVER));
            }
            DescentPhase::Relic => assert!(game.apply(Action::Relic, 0, NEVER)),
            DescentPhase::Camp => assert!(game.apply(Action::Heal, NEVER, NEVER)),
            _ => panic!(
                "Endless run ended at sector {} row {}",
                game.view.sector, game.view.row
            ),
        }
        assert!(game.view.revision < 800);
    }
    assert!(game.view.wins >= 4);
}

#[test]
fn both_kits_can_clear_seeded_campaigns_from_title_to_warden() {
    for kit in 0..2 {
        let mut cleared = 0;
        for (seed, echo) in [
            (37, DescentEcho::Sweep),
            (101, DescentEcho::Break),
            (5181, DescentEcho::Ward),
            (6209, DescentEcho::Sweep),
        ] {
            let mut game = new_descent_with_echo(seed, kit, echo);
            loop {
                match game.view.phase {
                    DescentPhase::Route => {
                        let row = game.view.row;
                        let lane = (0..LANES)
                            .filter(|&lane| game.preview(Action::Travel, lane, NEVER).is_some())
                            .max_by_key(|&lane| {
                                let preference = match game.view.route
                                    [usize::from(row * LANES + lane)]
                                {
                                    DescentNode::Camp if game.view.hp + 8 <= game.view.max_hp => 5,
                                    DescentNode::Vault => 4,
                                    DescentNode::Camp => 3,
                                    DescentNode::Elite if row >= 4 && game.view.hp >= 26 => 2,
                                    DescentNode::Patrol => 1,
                                    _ => 0,
                                };
                                (preference, lane == 1)
                            })
                            .unwrap();
                        assert!(game.apply(Action::Travel, lane, NEVER));
                    }
                    DescentPhase::Fight => game = play_round(&game),
                    DescentPhase::Draft => {
                        let pick = game
                            .view
                            .draft
                            .iter()
                            .position(|id| [11, 5, 16, 14, 17].contains(id));
                        assert!(game.apply(Action::Draft, pick.map_or(NEVER, |i| i as u8), NEVER));
                    }
                    DescentPhase::Relic => {
                        let pick = [0, 2, 1, 4, 3, 5]
                            .into_iter()
                            .find_map(|id| game.view.draft.iter().position(|&choice| choice == id))
                            .unwrap();
                        assert!(game.apply(Action::Relic, pick as u8, NEVER));
                    }
                    DescentPhase::Camp => {
                        if game.view.hp + 5 <= game.view.max_hp {
                            assert!(game.apply(Action::Heal, NEVER, NEVER));
                        } else {
                            let pick = game
                                .view
                                .deck
                                .iter()
                                .position(|id| [2, 4, 9, 10, 11, 14, 16, 17].contains(id))
                                .unwrap_or(0);
                            assert!(game.apply(Action::Temper, pick as u8, NEVER));
                        }
                    }
                    DescentPhase::Won => {
                        cleared += 1;
                        break;
                    }
                    DescentPhase::Lost => break,
                }
                assert!(game.view.revision < 800);
            }
            println!(
                "kit {kit}, seed {seed}: depth {}, hp {}, fights {}, relics {}",
                game.view.row + 1,
                game.view.hp,
                game.view.wins,
                game.view.relics.len()
            );
        }
        assert!(
            cleared > 0,
            "kit {kit} must be capable of defeating the Warden"
        );
    }
}
