use super::*;

#[test]
fn a_fold_converts_unused_force_and_rebounds_from_the_contact_point() {
    let mut game = new_rift_battle(false, 0, 1, 0);
    game.seats[0].hand = vec![2];
    game.seats[1].shield = 3;
    game.seats[1].anchor = 2;
    game.pressure = 4;
    assert!(game.apply(0, FOLD, 5, 0));
    let forecast = game.preview(0, PLAY, 0).unwrap();
    assert_eq!(forecast.fracture, 1);
    assert_eq!(forecast.tip, 6);
    assert_eq!(forecast.strike, 9);
    assert_eq!(forecast.hp, [40, 34]);
    assert_eq!(forecast.pressure, 4);
    assert_eq!(forecast.fold, NONE);
    assert_eq!(forecast.scar, 6);
    assert_eq!(game.fold, Some(6));
    assert!(!game.apply(1, PLAY, 0, 1));
    assert!(!game.apply(0, PLAY, 0, 0));
    assert!(game.apply(0, PLAY, 0, 1));
    assert_eq!(game.view(0).hp, forecast.hp);
    assert_eq!(game.view(0).anchor, [0, 0]);
    assert!(!game.apply(0, FOLD, 5, 2));
    assert_eq!(game.view(0).tip, forecast.tip);
}

#[test]
fn shared_pressure_can_reverse_and_private_cards_never_cross_seats() {
    let mut game = new_rift_battle(false, 0, 1, 0);
    game.seats[0].hand = vec![0];
    assert!(game.view(1).hand.is_empty());
    assert!(game.apply(0, PLAY, 0, 0));
    assert!(game.apply(0, PASS, 0, 1));
    assert!(game.view(0).hand.is_empty());
    assert!(game.view(255).hand.is_empty());
    assert!(game.apply(1, FOLD, 5, 2));
    assert!(!game.apply(1, FOLD, 5, 3));
    game.seats[1].hand = vec![5];
    assert!(game.apply(1, PLAY, 0, 3));
    assert_eq!(game.pressure, 5);
    assert_eq!(game.seats[0].hp, 30);
    assert_eq!(game.view(1).tip, 6);
    assert!(game.apply(1, PASS, 0, 4));
    assert!(!game.apply(0, FOLD, 5, 5));
    assert!(game.apply(0, FOLD, 6, 5));
    game.seats[0].hand = vec![0];
    assert!(game.apply(0, PLAY, 0, 6));
    assert_eq!(game.scar, Some(9));
    assert!(game.apply(0, FOLD, 5, 7));
    assert_eq!(game.fold, Some(6));
}

#[test]
fn walls_deal_damage_and_reset_the_crack_without_consuming_a_fold() {
    let mut game = new_rift_battle(false, 0, 1, 0);
    game.pressure = 3;
    game.seats[0].hand = vec![2];
    assert!(!game.apply(0, FOLD, 4, 0));
    assert!(game.apply(0, FOLD, 3, 0));
    assert!(game.apply(0, PLAY, 0, 1));
    assert_eq!(game.view(0).tip, 12);
    assert_eq!(game.pressure, 1);
    assert_eq!(game.fold, Some(0));
    assert_eq!(game.view(0).strike, 3);
    assert!(game.apply(0, PASS, 0, 2));
    game.seats[1].hand = vec![17];
    assert!(game.apply(1, PLAY, 0, 3));
    assert_eq!(game.view(1).hp, [30, 39]);
    assert_eq!(game.pressure, 0);
    assert_eq!(game.fold, None);
}

#[test]
fn a_free_push_before_contact_changes_the_same_hands_damage() {
    let mut direct = new_rift_battle(false, 0, 1, 0);
    direct.pressure = -2;
    direct.fold = Some(3);
    direct.seats[0].hand = vec![0, 6];
    let mut approach = direct.clone();

    assert!(direct.apply(0, PLAY, 0, 0));
    assert_eq!(direct.view(0).strike, 3);
    assert!(direct.apply(0, PLAY, 0, 1));

    assert!(approach.apply(0, PLAY, 1, 0));
    assert_eq!(approach.view(0).pressure, -1);
    assert!(approach.apply(0, PLAY, 0, 1));
    assert_eq!(approach.view(0).strike, 4);

    assert_eq!(direct.pressure, approach.pressure);
    assert_eq!(direct.energy, approach.energy);
    assert_eq!((direct.seats[1].hp, approach.seats[1].hp), (37, 36));
}

#[test]
fn every_print_preserves_card_inventory_and_pressure_bounds() {
    for id in 0..PRINTS.len() as u8 {
        for (pressure, fold) in (-11..=11).flat_map(|position| {
            std::iter::once(None)
                .chain(FOLD_POSITIONS.into_iter().map(Some))
                .filter(move |fold| *fold != Some(position as i8))
                .map(move |fold| (position, fold))
        }) {
            let mut game = new_rift_battle(false, 0, 2, 0);
            game.seats[0].hand.push(id);
            let count = game.seats[0].draw.len() + game.seats[0].hand.len();
            game.pressure = pressure;
            game.fold = fold;
            assert!(game.apply(0, PLAY, 5, 0));
            assert!(game.pressure.abs() < EDGE);
            assert_ne!(game.fold, Some(game.pressure as i8));
            let seat = &game.seats[0];
            assert_eq!(
                seat.draw.len() + seat.hand.len() + seat.discard.len(),
                count
            );
        }
    }
}

#[test]
fn seeded_expeditions_reach_every_rival_and_replay() {
    for deck in 0..3 {
        let mut final_stages = [0; 4];
        let wins = (1..=8)
            .filter(|seed| {
                let mut game = new_rift_battle(true, deck, 0, *seed);
                let mut replay = new_rift_battle(true, deck, 0, *seed);
                while game.phase != BattlePhase::Ended {
                    let (command, slot) = if game.phase == BattlePhase::Reward {
                        if game.seats[0].hp >= 24 {
                            (SWAP, 4)
                        } else {
                            (REST, 0)
                        }
                    } else {
                        ai::choose(&game, game.turn)
                    };
                    let actor = game.turn as u8;
                    let revision = game.revision;
                    assert!(game.apply(actor, command, slot, revision));
                    assert!(replay.apply(actor, command, slot, revision));
                    assert_eq!(game.view(0).hand, replay.view(0).hand);
                    assert_eq!(game.view(0).hp, replay.view(0).hp);
                    assert_eq!(game.pressure, replay.pressure);
                    assert_eq!(game.fold, replay.fold);
                    assert_eq!(game.scar, replay.scar);
                    assert_eq!(game.echo, replay.echo);
                    assert_eq!(game.energy, replay.energy);
                    assert_eq!(game.view(0).tip, replay.view(0).tip);
                }
                final_stages[usize::from(game.stage)] += 1;
                game.stage == 3 && game.winner == 0
            })
            .count();
        println!("starter {deck}: {wins}/8 completed; battles reached {final_stages:?}");
        assert!(
            wins > 0,
            "starter {deck} could not clear a seeded expedition"
        );
    }
}

#[test]
fn crossing_an_echo_before_a_fold_charges_once_and_leaves_a_new_echo() {
    let mut game = new_rift_battle(false, 0, 1, 0);
    game.scar = Some(3);
    game.echo = true;
    game.fold = Some(6);
    game.seats[0].hand = vec![2, 0];
    game.seats[1].shield = 4;

    let both = game.preview(0, PLAY, 0).unwrap();
    assert_eq!((both.echo_tip, both.echo_strike), (3, 3));
    assert_eq!((both.tip, both.strike), (6, 7));
    assert_eq!(both.hp, [40, 34]);
    assert_eq!((both.energy, both.echo_refund_used), (2, true));
    assert!(game.apply(0, PLAY, 0, 0));
    assert!(game.echo);
    assert_eq!(game.scar, Some(6));
    assert!(game.apply(0, FOLD, 4, 1));
    assert!(game.apply(0, PLAY, 0, 2));
    assert_eq!(game.scar, Some(3));
    game.seats[0].hand = vec![6];
    game.pressure = 2;
    assert!(game.apply(0, PLAY, 0, 3));
    assert_eq!(game.energy, 0);
    assert!(!game.echo);
}

#[test]
fn opponent_can_steal_an_echo_but_a_fold_stops_the_stroke_before_it() {
    let mut game = new_rift_battle(false, 0, 1, 0);
    game.scar = Some(-6);
    game.echo = true;
    game.fold = Some(-3);
    game.seats[1].hand = vec![2, 0];
    assert!(game.apply(0, PASS, 0, 0));
    let blocked = game.preview(1, PLAY, 0).unwrap();
    assert_eq!((blocked.tip, blocked.echo_tip), (-3, NONE));

    let forecast = game.preview(1, PLAY, 1).unwrap();
    assert_eq!(forecast.echo_strike, 0);
    game.fold = None;
    assert!(game.apply(1, PLAY, 0, 1));
    assert_eq!(game.view(1).echo_tip, -6);
    assert_eq!(game.seats[0].hp, 37);
    assert_eq!(game.energy, 2);
}

#[test]
fn first_rival_intent_matches_the_response_played_out() {
    let mut game = new_rift_battle(true, 0, 0, 71);
    assert!(game.apply(0, PLAY, 0, 0));
    let intent = game.ai_move(true);
    let hp = game.seats[0].hp;
    assert!(game.apply(0, PASS, 0, 1));
    assert_eq!(&intent[..3], &game.ai_move(false));
    while game.turn == 1 && game.phase == BattlePhase::Fighting {
        let action = game.ai_move(false);
        assert!(game.apply(1, action[0], action[1], game.revision));
    }
    assert_eq!(game.seats[0].hp, hp - i16::from(intent[3]));
}

#[test]
fn expedition_arenas_change_rounds_walls_and_echo_damage() {
    let mut game = new_rift_battle(true, 0, 0, 3);
    game.advance(None);
    game.scar = Some(6);
    assert!(game.apply(0, PASS, 0, 0));
    assert!(!game.echo);
    assert!(game.apply(1, PASS, 0, 1));
    assert!(game.echo);
    assert_eq!((game.round, game.scar), (2, Some(6)));

    game.advance(None);
    assert!(!game.echo);
    game.pressure = 9;
    game.fold = None;
    game.seats[0].hand = vec![0];
    assert!(game.apply(0, PLAY, 0, 2));
    assert_eq!((game.view(0).strike, game.pressure), (6, 0));

    game.advance(None);
    game.scar = Some(3);
    game.echo = true;
    game.seats[0].hand = vec![1];
    assert!(game.apply(0, PLAY, 0, 3));
    assert_eq!(game.view(0).echo_strike, 5);
    assert_eq!(game.seats[1].hp, game.seats[1].max_hp - 5);
}
