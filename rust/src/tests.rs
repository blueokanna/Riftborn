use crate::api::game::*;
use crate::geometry::Grid;

fn place(turn: u8, card: u8, x: i8, y: i8, rotation: u8) -> Move {
    Move {
        turn,
        card,
        x,
        y,
        rotation,
        verb: Verb::Place,
    }
}
fn rest(turn: u8) -> Move {
    Move {
        verb: Verb::Gather,
        ..place(turn, 0, 0, 0, 0)
    }
}
fn close(game: &mut Match) -> Life {
    let action = game.suggest(0).unwrap();
    let preview = game.preview(action);
    assert_eq!(game.table().turn, 0);
    assert_eq!(preview.births.len(), 1);
    let committed = game.commit(action);
    assert_eq!(preview.births, committed.births);
    committed.births[0].clone()
}

#[test]
fn maturity_shell_and_atomic_rejection() {
    let mut game = start_match(7);
    let life = close(&mut game);
    assert_eq!((life.owner, life.points, life.cells.len()), (0, 2, 4));
    assert_eq!(game.commit(rest(0)).rule, Rule::Stale);
    assert!(game.commit(rest(1)).harvest.is_empty());
    assert_eq!(game.commit(rest(2)).harvest, vec![life]);
    assert!(game.table().regions[0].shell);
    game.commit(rest(3));
    game.commit(rest(4));
    assert_eq!(game.table().scores, [2, 0]);
}

#[test]
fn breaking_and_restoring_a_face_resets_its_identity() {
    let (mut game, original, slot) = (0..100)
        .find_map(|seed| {
            let mut game = start_match(seed);
            let original = close(&mut game);
            let slot = game.table().hand.iter().position(|&s| s == 0)?;
            Some((game, original, slot as u8))
        })
        .unwrap();
    // Player two opens the region; the other player's wait lets them restore it.
    let shift = Move {
        verb: Verb::Shift,
        ..place(1, 1, 3, 3, 2)
    };
    assert_eq!(
        game.commit(shift).losses.as_slice(),
        std::slice::from_ref(&original)
    );
    assert_eq!(game.commit(Move { turn: 2, ..shift }).rule, Rule::Fixed);
    game.commit(rest(2));
    let birth = game.commit(place(3, slot, 3, 3, 0)).births.pop().unwrap();
    assert_eq!(birth.cells, original.cells);
    assert_ne!(birth.id, original.id);
    assert_eq!((birth.born, birth.owner), (3, 1));
}

#[test]
fn invalid_coordinates_cards_and_angles_leave_turn_intact() {
    let mut game = start_match(0);
    for (action, rule) in [
        (place(0, 0, -128, 127, 0), Rule::Outside),
        (place(0, 255, 0, 0, 0), Rule::UnknownCard),
        (place(0, 0, 3, 3, 255), Rule::Angle),
        (place(0, 0, 0, 6, 0), Rule::Detached),
        (
            Move {
                verb: Verb::Shift,
                ..place(0, 1, 5, 3, 2)
            },
            Rule::Unchanged,
        ),
    ] {
        assert_eq!(game.commit(action).rule, rule);
        assert_eq!(game.table().turn, 0);
    }
}

fn line(id: u8, x: i8, y: i8, rotation: u8) -> Piece {
    Piece {
        id,
        shape: 0,
        x,
        y,
        rotation,
        fixed: false,
    }
}
#[test]
fn shared_divider_splits_and_removal_merges() {
    let mut board = vec![
        line(1, 0, 0, 0),
        line(2, 2, 0, 0),
        line(3, 4, 0, 1),
        line(4, 4, 2, 2),
        line(5, 2, 2, 2),
        line(6, 0, 2, 3),
    ];
    let original = Grid::from_board(&board, None).faces();
    assert_eq!(original[0].cells.len(), 8);
    board.push(line(7, 2, 0, 1));
    let split = Grid::from_board(&board, None).faces();
    assert_eq!(split.len(), 2);
    for f in split {
        assert_eq!(f.cells.len(), 4);
        assert_eq!(f.boundary.iter().filter(|(_, id)| *id == 7).count(), 2);
    }
    assert_eq!(
        Grid::from_board(&board, Some(7)).faces()[0].boundary,
        original[0].boundary
    );
    let spur = Piece {
        id: 8,
        shape: 11,
        x: 1,
        y: 0,
        rotation: 1,
        fixed: false,
    };
    board.pop();
    board.push(spur);
    assert_eq!(
        Grid::from_board(&board, None).faces()[0].boundary,
        original[0].boundary
    );
}

#[test]
fn complete_seeded_matches_have_deterministic_replay() {
    for seed in 0..16 {
        let mut game = start_match(seed);
        let mut replay = start_match(seed);
        for turn in 0..24 {
            let mut action = rest(turn);
            if game.preview(action).harvest.is_empty() {
                for slot in 0..3 {
                    if let Some(found) = game.suggest(slot) {
                        action = found;
                        break;
                    }
                }
            }
            let preview = game.preview(action);
            let committed = game.commit(action);
            assert_eq!(committed.rule, Rule::Legal);
            assert_eq!(preview.births, committed.births);
            assert_eq!(replay.commit(action).births, committed.births);
        }
        assert_eq!(game.table().scores, replay.table().scores);
        assert_eq!(game.commit(rest(24)).rule, Rule::Finished);
    }
}
