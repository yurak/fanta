# frozen_string_literal: true

require 'rails_helper'

RSpec.configure do |config|
  # Specify a root folder where Swagger JSON files are generated
  # NOTE: If you're using the rswag-api to serve API descriptions, you'll need
  # to ensure that it's configured to serve Swagger from the same folder
  config.openapi_root = Rails.root.join('swagger').to_s

  # Define one or more Swagger documents and provide global metadata for each one
  # When you run the 'rswag:specs:swaggerize' rake task, the complete Swagger will
  # be generated at the provided relative path under openapi_root
  # By default, the operations defined in spec files are added to the first
  # document below. You can override this behavior by adding a openapi_spec tag to the
  # the root example_group in your specs, e.g. describe '...', openapi_spec: 'v2/swagger.json'
  config.openapi_specs = {
    'v1/swagger.yaml' => {
      openapi: '3.0.1',
      info: {
        title: 'MantraFootball API V1',
        version: 'v1'
      },
      paths: {},
      servers: [
        {
          url: 'http://localhost:3333'
        },
        {
          url: 'https://staging.mantrafootball.org'
        },
        {
          url: 'https://mantrafootball.org'
        }
      ],
      components: {
        schemas: {
          club: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              code: { type: :string, example: 'MIL' },
              color: { type: :string, example: 'DB0A23' },
              kit_path: { type: :string, example: 'https://aws.com/assets/path/kit.png' },
              logo_path: { type: :string, example: 'https://aws.com/assets/path/logo.png' },
              name: { type: :string, example: 'Milan' },
              profile_kit_path: { type: :string, example: 'https://aws.com/assets/path/kit.png' },
              status: { type: :string, example: 'active', description: 'Available values: active, archived' },
              tm_url: { type: :string, example: 'https://www.transfermarkt.com/ac-mailand/startseite/verein/5', nullable: true },
              tournament_id: { type: :integer, example: 321 }
            },
            required: %w[id code name]
          },
          current_season_stats: {
            type: :object,
            properties: {
              assists: { type: :integer, example: 5 },
              base_score: { example: '7.42' },
              caught_penalty: { type: :integer, example: 5 },
              cleansheet: { type: :integer, example: 5 },
              conceded_penalty: { type: :integer, example: 5 },
              failed_penalty: { type: :integer, example: 5 },
              goals: { type: :integer, example: 5 },
              missed_goals: { type: :integer, example: 5 },
              missed_penalty: { type: :integer, example: 5 },
              own_goals: { type: :integer, example: 5 },
              penalties_won: { type: :integer, example: 5 },
              played_matches: { type: :integer, example: 25 },
              played_minutes: { type: :integer, example: 777 },
              red_card: { type: :integer, example: 5 },
              saves: { type: :integer, example: 5 },
              scored_penalty: { type: :integer, example: 5 },
              total_score: { example: '8.99' },
              yellow_card: { type: :integer, example: 5 }
            }
          },
          division: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              level: { type: :string, example: 'A' },
              leagues: { type: :array, items: { '$ref' => '#/components/schemas/league_base' } }
            },
            required: %w[id level]
          },
          error_unauthorized: {
            type: :object,
            properties: {
              errors: {
                type: :array,
                items: {
                  type: :object,
                  properties: {
                    key: { type: :string, example: 'unauthorized' },
                    message: { type: :string, example: 'Sign in to continue' }
                  },
                  required: %w[key message]
                }
              }
            },
            required: %w[errors]
          },
          error_not_found: {
            type: :object,
            properties: {
              errors: {
                type: :array,
                items: {
                  type: :object,
                  properties: {
                    key: { type: :string, example: 'not_found' },
                    message: { type: :string, example: 'Resource not found' }
                  },
                  required: %w[key message]
                }
              }
            },
            required: %w[errors]
          },
          leaderboard_entry: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              rank: { type: :integer, example: 5 },
              value: { type: :number, example: 75.12 },
              matches: { type: :integer, example: 340 },
              champion_number: { type: :integer, example: 4, nullable: true },
              name: { type: :string, example: 'Maximillian' },
              avatar_path: { type: :string, example: 'https://aws.com/assets/avatar.png' },
              team_logos: { type: :array, items: { type: :string } },
              extra_teams: { type: :integer, example: 2 },
              profile_path: { type: :string, example: '/managers/123' }
            },
            required: %w[id rank value name]
          },
          league: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              auction_type: { type: :string, example: 'blind_bids', description: 'Available values: blind_bids, live' },
              cloning_status: { type: :string, example: 'unclonable', description: 'Available values: unclonable, cloneable' },
              division: { type: :string, example: 'A1', nullable: true },
              division_id: { type: :integer, example: '123', nullable: true },
              leader: { type: :string, example: 'Rossoneri', nullable: true },
              leader_logo: { type: :string, example: 'https://s3.amazonaws.com/teams/default.png', nullable: true },
              link: { type: :string, example: '/leagues/link' },
              mantra_format: { type: :boolean, example: true, description: 'true for Mantra, false for national and eurocup leagues' },
              max_avg_def_score: { type: :string, example: '8.0' },
              min_avg_def_score: { type: :string, example: '7.0' },
              name: { type: :string, example: 'San Siro' },
              promotion: { type: :integer, example: 2 },
              relegation: { type: :integer, example: 3 },
              round: { type: :integer, example: 13 },
              season_id: { type: :integer, example: 123 },
              season_end_year: { type: :integer, example: 2024 },
              season_start_year: { type: :integer, example: 2023 },
              status: { type: :string, example: :integer, description: 'Available values: initial, active, archived' },
              teams_count: { type: :integer, example: 8 },
              tournament_id: { type: :integer, example: 321 },
              transfer_status: { type: :string, example: 'closed', description: 'Available values: closed, open' }
            },
            required: %w[id name]
          },
          league_base: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              division: { type: :string, example: 'A1', nullable: true },
              division_id: { type: :integer, example: 123, nullable: true },
              link: { type: :string, example: '/leagues/link' },
              name: { type: :string, example: 'San Siro' },
              promotion: { type: :integer, example: 2 },
              relegation: { type: :integer, example: 3 },
              season_id: { type: :integer, example: 123 },
              status: { type: :string, example: 'active', description: 'Available values: initial, active, archived' },
              tournament_id: { type: :integer, example: 321 },
              results: { type: :array, items: { '$ref' => '#/components/schemas/result_base' }, nullable: true }
            },
            required: %w[id name]
          },
          national_team: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              code: { type: :string, example: 'it' },
              color: { type: :string, example: 'DB0A23' },
              kit_path: { type: :string, example: 'https://aws.com/assets/path/kit.png' },
              name: { type: :string, example: 'Italy' },
              profile_kit_path: { type: :string, example: 'https://aws.com/assets/path/kit.png' },
              status: { type: :string, example: 'active', description: 'Available values: active, archived' },
              tournament_id: { type: :integer, example: 321 }
            },
            required: %w[id code name]
          },
          player: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              appearances: { type: :integer, example: 36 },
              avatar_path: { type: :string, example: 'https://aws.com/assets/path/kit.png' },
              average_base_score: { example: '7.65' },
              average_price: { type: :float, example: 33.3, nullable: true },
              average_total_score: { example: '7.89' },
              club: { '$ref' => '#/components/schemas/club' },
              first_name: { type: :string, example: 'David', nullable: true },
              league_price: { type: :integer, example: 25, nullable: true },
              league_team_logo: { type: :string, example: 'https://aws.com/assets/path/team.png', nullable: true },
              name: { type: :string, example: 'Beckham' },
              position_classic_arr: { type: :array, items: { type: :string, example: 'RB' }, example: %w[RB WB] },
              position_ital_arr: { type: :array, items: { type: :string, example: 'Dd' }, example: %w[Dd E] },
              teams_count: { type: :integer, example: 13 },
              age: { type: :integer, example: 33, nullable: true },
              birth_date: { type: :string, example: 'Apr 17, 1996' },
              country: { type: :string, example: 'Italy', nullable: true },
              height: { type: :integer, example: 189, nullable: true },
              leagues: { type: :array, items: { type: :integer, example: 44 }, example: [44, 55] },
              national_team: { '$ref' => '#/components/schemas/national_team', nullable: true },
              number: { type: :integer, example: 189, nullable: true },
              profile_avatar_path: { type: :string, example: 'https://aws.com/assets/path/kit.png' },
              stats_price: { type: :integer, example: 15 },
              team_ids: { type: :array, items: { type: :integer, example: 444 }, example: [444, 555] },
              tm_price: { type: :integer, example: 1_000_000, nullable: true },
              tm_url: { type: :string, example: 'https://www.transfermarkt.com/profil/spieler/123', nullable: true },
              appearances_max: { type: :integer, example: 38 },
              club_transfers: { type: :array, items: { '$ref' => '#/components/schemas/club_transfer' } },
              nationality: { type: :string, example: 'it', nullable: true, description: 'ISO country code, lowercased' },
              newbie: { type: :boolean, example: false },
              profile_kit_path: { type: :string, example: 'https://aws.com/assets/path/kit.png' },
              season_score: { example: '7.42' },
              teams: { type: :array, items: { '$ref' => '#/components/schemas/player_team' } },
              teams_count_max: { type: :integer, example: 15 },
              wishlist_id: { type: :integer, example: 123, nullable: true },
              wishlistable: { type: :boolean, example: true },
              wishlisted: { type: :boolean, example: false }
            },
            required: %w[id name]
          },
          club_transfer: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              fee: { type: :string, example: 'free transfer', nullable: true },
              loan: { type: :boolean, example: false },
              market_value: { type: :string, example: '€3.50m', nullable: true },
              new_club: { '$ref' => '#/components/schemas/club', nullable: true },
              new_club_name: { type: :string, example: 'Juventus', nullable: true,
                               description: 'The name Transfermarkt gives, the only one we have for a club we do not carry' },
              old_club: { '$ref' => '#/components/schemas/club', nullable: true },
              old_club_name: { type: :string, example: 'Fiorentina', nullable: true },
              start_date: { type: :string, example: '01/07/2026', nullable: true }
            },
            required: %w[id]
          },
          player_team: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              human_name: { type: :string, example: 'Rossoneri' },
              logo_path: { type: :string, example: 'https://aws.com/assets/path/team.png' },
              league_id: { type: :integer, example: 123 },
              league_name: { type: :string, example: 'San Siro' },
              division_name: { type: :string, example: 'A1', nullable: true },
              auction_id: { type: :integer, example: 123, nullable: true },
              auction_number: { type: :integer, example: 2, nullable: true },
              auction_date: { type: :string, example: '2026-08-16T15:06:07.521Z', nullable: true },
              price: { type: :integer, example: 25, nullable: true }
            },
            required: %w[id]
          },
          player_bid: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              status: { type: :string, example: 'success' },
              price: { type: :integer, example: 123 },
              player: { '$ref' => '#/components/schemas/player_base' },
              auction_bids: {
                type: :object,
                additionalProperties: {
                  type: :array,
                  items: { '$ref' => '#/components/schemas/player_bid_slim' }
                }
              }
            },
            required: %w[id status price]
          },
          player_bid_slim: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              status: { type: :string, example: 'success' },
              price: { type: :integer, example: 123 },
              team: { '$ref' => '#/components/schemas/team_slim' }
            },
            required: %w[id status price]
          },
          player_season_stat: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              assists: { type: :integer, example: 5 },
              base_score: { example: '7.42' },
              caught_penalty: { type: :integer, example: 5 },
              cleansheet: { type: :integer, example: 5 },
              club_id: { type: :integer, example: 123 },
              conceded_penalty: { type: :integer, example: 5 },
              failed_penalty: { type: :integer, example: 5 },
              goals: { type: :integer, example: 5 },
              missed_goals: { type: :integer, example: 5 },
              missed_penalty: { type: :integer, example: 5 },
              own_goals: { type: :integer, example: 5 },
              penalties_won: { type: :integer, example: 5 },
              played_matches: { type: :integer, example: 25 },
              played_minutes: { type: :integer, example: 777 },
              player_id: { type: :integer, example: 123 },
              position_price: { type: :integer, example: 15 },
              position_classic_arr: { type: :array, items: { type: :string, example: 'RB' }, example: %w[RB WB] },
              position_ital_arr: { type: :array, items: { type: :string, example: 'Dd' }, example: %w[Dd E] },
              red_card: { type: :integer, example: 5 },
              saves: { type: :integer, example: 5 },
              scored_penalty: { type: :integer, example: 5 },
              season_id: { type: :integer, example: 123 },
              total_score: { example: '8.99' },
              tournament_id: { type: :integer, example: 123 },
              yellow_card: { type: :integer, example: 5 },
              club_logo_path: { type: :string, example: 'https://aws.com/assets/path/club.png', nullable: true },
              season: { '$ref' => '#/components/schemas/season', nullable: true },
              sixties: { type: :integer, example: 21, description: 'Appearances of 60 minutes or more' }
            },
            required: %w[id]
          },
          player_stats: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              current_season_stat: { '$ref' => '#/components/schemas/current_season_stats' },
              current_season_stat_eurocup: { '$ref' => '#/components/schemas/current_season_stats' },
              current_season_stat_national: { '$ref' => '#/components/schemas/current_season_stats' },
              round_stats: { type: :array, items: { '$ref' => '#/components/schemas/round_stats' } },
              round_stats_eurocup: { type: :array, items: { '$ref' => '#/components/schemas/round_stats' } },
              round_stats_national: { type: :array, items: { '$ref' => '#/components/schemas/round_stats' } },
              season_stats: { type: :array, items: { '$ref' => '#/components/schemas/player_season_stat' } },
              seasons: { type: :array, items: { '$ref' => '#/components/schemas/season' },
                         description: 'Every season the player has stats for, newest first' }
            },
            required: %w[id]
          },
          page_meta: {
            type: :object,
            properties: {
              per_page: { type: :integer, example: 100 },
              total_pages: { type: :integer, example: 194 },
              current_page: { type: :integer, example: 1 }
            }
          },
          list_meta: {
            type: :object,
            properties: {
              size: { type: :integer, example: 19_366, description: 'total records' },
              page: { '$ref' => '#/components/schemas/page_meta' }
            }
          },
          player_base: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              appearances: { type: :integer, example: 33 },
              appearances_max: { type: :integer, example: 38 },
              avatar_path: { type: :string, example: 'https://aws.com/assets/path/kit.png' },
              average_base_score: { example: '7.65' },
              average_price: { type: :float, example: 33.3, nullable: true },
              average_total_score: { example: '7.89' },
              club: { '$ref' => '#/components/schemas/club' },
              first_name: { type: :string, example: 'David', nullable: true },
              league_price: { type: :integer, example: 25, nullable: true },
              league_team_logo: { type: :string, example: 'https://aws.com/assets/path/team.png', nullable: true },
              name: { type: :string, example: 'Beckham' },
              newbie: { type: :boolean, example: false },
              position_classic_arr: { type: :array, items: { type: :string, example: 'RB' }, example: %w[RB WB] },
              position_ital_arr: { type: :array, items: { type: :string, example: 'Dd' }, example: %w[Dd E] },
              teams_count: { type: :integer, example: 13 },
              teams_count_max: { type: :integer, example: 15 }
            },
            required: %w[id name]
          },
          result: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              best_lineup: { type: :string, example: '99.5' },
              draws: { type: :integer, example: 3 },
              form: { type: :array, items: { type: :string, example: 'W' }, example: %w[W D L], nullable: true },
              goals_difference: { type: :integer, example: 13 },
              history: {
                type: :array,
                items: {
                  type: :object,
                  nullable: true,
                  properties: {
                    pos: { type: :integer, example: 5, description: 'position' },
                    p: { type: :integer, example: 33, description: 'points' },
                    sg: { type: :integer, example: 33, description: 'scored_goals' },
                    mg: { type: :integer, example: 33, description: 'missed_goals' },
                    w: { type: :integer, example: 33, description: 'wins' },
                    d: { type: :integer, example: 33, description: 'draws' },
                    l: { type: :integer, example: 33, description: 'loses' },
                    ts: { type: :string, example: '599.5', description: 'total_score' }
                  }
                },
                nullable: true
              },
              league_id: { type: :integer, example: 123 },
              loses: { type: :integer, example: 3 },
              matches_played: { type: :integer, example: 9 },
              missed_goals: { type: :integer, example: 19 },
              next_opponent_id: { type: :integer, example: 123, nullable: true, description: 'Team id of next opponent' },
              points: { type: :integer, example: 43 },
              scored_goals: { type: :integer, example: 53 },
              team: { '$ref' => '#/components/schemas/team' },
              total_score: { type: :string, example: '899.5' },
              wins: { type: :integer, example: 3 }
            },
            required: %w[id league_id team]
          },
          result_base: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              points: { type: :integer, example: 43 },
              team_code: { type: :string, example: 'ROS' },
              team_id: { type: :integer, example: 123 },
              team_logo: { type: :string, example: 'https://s3.amazonaws.com/teams/default.png' },
              team_name: { type: :string, example: 'Rossoneri' }
            },
            required: %w[id team_id team_name points]
          },
          round_stats: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              assists: { example: '1.0' },
              base_score: { example: '7.42' },
              caught_penalty: { example: '1.0' },
              cleansheet: { type: :boolean, example: true },
              club_id: { type: :integer, example: 5, nullable: true },
              conceded_penalty: { type: :integer, example: 5 },
              failed_penalty: { example: '1.0' },
              goals: { example: '1.0' },
              missed_goals: { example: '1.0' },
              missed_penalty: { example: '1.0' },
              own_goals: { example: '1.0' },
              penalties_won: { type: :integer, example: 5 },
              played_minutes: { type: :integer, example: 777 },
              player_id: { type: :integer, example: 123 },
              red_card: { type: :boolean, example: false },
              saves: { type: :integer, example: 5 },
              scored_penalty: { example: '1.0' },
              total_score: { example: '8.99' },
              tournament_round_id: { type: :integer, example: 5 },
              tournament_round_number: { type: :integer, example: 5 },
              yellow_card: { type: :boolean, example: false },
              club_logo_path: { type: :string, example: 'https://aws.com/assets/path/club.png', nullable: true }
            }
          },
          season: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              end_year: { type: :integer, example: 2024 },
              start_year: { type: :integer, example: 2023 }
            },
            required: %w[id end_year start_year]
          },
          team: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              budget: { type: :integer, example: 260 },
              code: { type: :string, example: 'ROS' },
              human_name: { type: :string, example: 'Rossoneri' },
              league_id: { type: :integer, example: 123, nullable: true },
              logo_path: { type: :string, example: 'https://aws.com/assets/path/team.png' },
              players: { type: :array, items: { type: :integer, example: 13 }, example: %w[13 4323 954] },
              user_id: { type: :integer, example: 123, nullable: true }
            },
            required: %w[id]
          },
          team_slim: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              human_name: { type: :string, example: 'Rossoneri' },
              logo_path: { type: :string, example: 'https://aws.com/assets/path/team.png' }
            },
            required: %w[id]
          },
          team_match: {
            type: :object,
            description: 'One line of a team\'s fixture list, always from THAT team\'s side: ' \
                         'score and goals are its own, and the opponent carries the other pair.',
            properties: {
              id: { type: :integer, example: 102_676, description: 'Match id' },
              tour: {
                type: :object,
                properties: {
                  id: { type: :integer, example: 25_541 },
                  number: { type: :integer, example: 22 },
                  status: { type: :string, example: 'closed',
                            enum: %w[inactive set_lineup locked closed postponed] },
                  deadline: { type: :string, format: :'date-time', nullable: true }
                }
              },
              opponent: { '$ref' => '#/components/schemas/team_slim_coded' },
              home: { type: :boolean, example: true },
              score: { type: :number, example: 73.5, nullable: true,
                       description: 'Null until the round locks: a lineup set before the ' \
                                    'deadline is nobody else\'s business. Nought once it has, ' \
                                    'when no lineup was fielded' },
              opponent_score: { type: :number, example: 68.0, nullable: true },
              goals: { type: :integer, example: 2, nullable: true },
              opponent_goals: { type: :integer, example: 1, nullable: true },
              result: { type: :string, example: 'W', enum: %w[W D L], nullable: true,
                        description: 'Only on a closed tour' }
            },
            required: %w[id tour opponent home]
          },
          team_slim_coded: {
            type: :object,
            properties: {
              id: { type: :integer, example: 5260 },
              code: { type: :string, example: 'RD' },
              human_name: { type: :string, example: 'Reservoir Dogs' },
              logo_path: { type: :string, example: 'https://aws.com/teams/rd.png' }
            },
            required: %w[id]
          },
          team_transfer_group: {
            type: :object,
            description: 'The transfers of one auction, newest auction first. A null auction ' \
                         'holds the moves made outside one.',
            properties: {
              auction_id: { type: :integer, example: 3450, nullable: true },
              auction_number: { type: :integer, example: 1, nullable: true },
              date: { type: :string, format: :'date-time', nullable: true },
              transfers: { type: :array, items: { '$ref' => '#/components/schemas/team_transfer' } }
            },
            required: %w[transfers]
          },
          team_transfer: {
            type: :object,
            properties: {
              id: { type: :integer, example: 296_521 },
              status: { type: :string, example: 'incoming', enum: %w[incoming outgoing left] },
              price: { type: :integer, example: 6 },
              player: { '$ref' => '#/components/schemas/team_transfer_player' }
            },
            required: %w[id status]
          },
          team_transfer_player: {
            type: :object,
            properties: {
              id: { type: :integer, example: 13_778 },
              name: { type: :string, example: 'Nunez' },
              first_name: { type: :string, example: 'Darwin' },
              avatar_path: { type: :string, example: 'https://aws.com/players/nunez.png' },
              kit_path: { type: :string, example: 'https://aws.com/kits/liverpool.png' },
              position_classic_arr: { type: :array, items: { type: :string, example: 'F' } },
              position_ital_arr: { type: :array, items: { type: :string, example: 'Pc' } },
              club: { '$ref' => '#/components/schemas/club' }
            },
            required: %w[id name]
          },
          team_transfers_meta: {
            type: :object,
            description: 'The seasons this team has transfers in, for the season picker.',
            properties: {
              league_id: { type: :integer, example: 807, nullable: true,
                           description: 'The league the returned groups are from' },
              leagues: { type: :array, items: { type: :object, properties: {
                id: { type: :integer, example: 807 },
                name: { type: :string, example: 'Wuppertal' },
                season: { type: :string, example: '2026-2027' }
              } } }
            },
            required: %w[leagues]
          },
          auction_meta: {
            type: :object,
            properties: {
              number: { type: :integer, example: 2, nullable: true },
              status: { type: :string, example: 'closed',
                        description: 'initial, sales, blind_bids, live or closed' },
              deadline: { type: :string, format: :'date-time', nullable: true }
            },
            required: %w[status]
          },
          auction_player: {
            type: :object,
            properties: {
              id: { type: :integer, example: 13_778 },
              name: { type: :string, example: 'Nunez', description: 'The SURNAME; first_name holds the rest' },
              first_name: { type: :string, example: 'Darwin', nullable: true },
              avatar_path: { type: :string, example: 'https://aws.com/players/nunez.png', nullable: true },
              kit_path: { type: :string, example: 'https://aws.com/kits/liverpool.png', nullable: true },
              positions: { type: :array, items: { type: :string, example: 'ST' } }
            },
            required: %w[id name positions]
          },
          auction_transfer: {
            type: :object,
            description: 'One player moving in or out at an auction, with what he went for',
            properties: {
              id: { type: :integer, example: 98_765 },
              price: { type: :integer, example: 30 },
              status: { type: :string, example: 'outgoing',
                        description: 'incoming (bought), outgoing (dropped) or left (released)' },
              player: { '$ref' => '#/components/schemas/auction_player' },
              team: { '$ref' => '#/components/schemas/team_slim' }
            },
            required: %w[id price status player team]
          },
          auction_ranking: {
            type: :object,
            properties: {
              team: { '$ref' => '#/components/schemas/team_slim' },
              value: { type: :integer, example: 45 }
            },
            required: %w[team value]
          },
          auction_team_sales: {
            type: :object,
            properties: {
              team: { '$ref' => '#/components/schemas/team_slim' },
              net_income: { type: :integer, example: 45 },
              dropped: { type: :array, items: { '$ref' => '#/components/schemas/auction_transfer' } },
              left: { type: :array, items: { '$ref' => '#/components/schemas/auction_transfer' },
                      description: 'Players released rather than sold, for nothing' }
            },
            required: %w[team net_income dropped left]
          },
          auction_purchase: {
            type: :object,
            description: 'A player bought at an auction, and the stage he was won in',
            properties: {
              id: { type: :integer, example: 98_765 },
              price: { type: :integer, example: 30 },
              status: { type: :string, example: 'incoming' },
              stage: { type: :integer, example: 1, nullable: true,
                       description: 'The auction round the winning bid was made in' },
              player: { '$ref' => '#/components/schemas/auction_player' },
              team: { '$ref' => '#/components/schemas/team_slim' }
            },
            required: %w[id price status player team]
          },
          auction_team_purchases: {
            type: :object,
            properties: {
              team: { '$ref' => '#/components/schemas/team_slim' },
              total_spent: { type: :integer, example: 40 },
              bought: { type: :array, items: { '$ref' => '#/components/schemas/auction_purchase' } }
            },
            required: %w[team total_spent bought]
          },
          auction_purchases: {
            type: :object,
            description: 'What every team of the league bought at one auction, dearest first. ' \
                         'stages lists the auction rounds, so a client can filter by one.',
            properties: {
              auction: { '$ref' => '#/components/schemas/auction_meta' },
              stages: { type: :array, items: { type: :integer, example: 1 } },
              current_team_id: { type: :integer, example: 5260, nullable: true,
                                 description: 'The signed-in manager\'s team in this league, if any' },
              teams: { type: :array, items: { '$ref' => '#/components/schemas/auction_team_purchases' } },
              top_spenders: { type: :array, items: { '$ref' => '#/components/schemas/auction_ranking' } },
              top_buy: { type: :array, items: { '$ref' => '#/components/schemas/auction_purchase' } }
            },
            required: %w[auction stages teams top_spenders top_buy]
          },
          auction_sales: {
            type: :object,
            description: 'What every team of the league let go at one auction. The signed-in ' \
                         'manager\'s own team comes first; the rest follow by net income.',
            properties: {
              auction: { '$ref' => '#/components/schemas/auction_meta' },
              teams: { type: :array, items: { '$ref' => '#/components/schemas/auction_team_sales' } },
              top_earners: { type: :array, items: { '$ref' => '#/components/schemas/auction_ranking' } },
              top_droppers: { type: :array, items: { '$ref' => '#/components/schemas/auction_ranking' } },
              top_sale: { type: :array, items: { '$ref' => '#/components/schemas/auction_transfer' } }
            },
            required: %w[auction teams top_earners top_droppers top_sale]
          },
          auction_entry: {
            type: :object,
            description: 'One auction of a league: its main row, plus the dropping-phase row ' \
                         'once a deadline is set. hidden marks an auction whose date is still ' \
                         'to be decided - the web keeps those behind "Show upcoming".',
            properties: {
              hidden: { type: :boolean, example: false },
              rows: { type: :array, items: { '$ref' => '#/components/schemas/auction_row' } }
            },
            required: %w[hidden rows]
          },
          auction_row: {
            type: :object,
            description: 'A row of the auctions index. The first half is what the web renders ' \
                         'directly (title, status_text and date come localized and formatted); ' \
                         'the second is the raw material a client with its own locale needs.',
            properties: {
              auction_id: { type: :integer, example: 1234 },
              number: { type: :integer, example: 2, nullable: true },
              kind: { type: :string, enum: %w[main dropping], example: 'main' },
              href: { type: :string, example: '/leagues/807/auctions/1234' },
              icon: { type: :string, example: '\u2696\ufe0f', description: 'An emoji, not a path' },
              icon_active: { type: :boolean, example: false },
              title: { type: :string, example: 'Auction #2 Intermediate' },
              title_status: { type: :string, example: 'completed', nullable: true },
              item_status: { type: :string, example: 'sales',
                             description: 'The auction\'s own status: initial, sales, blind_bids, live, closed' },
              transfers: { type: :string, example: '\U0001f504 3' },
              transfers_count: { type: :integer, example: 3 },
              transfers_status: { type: :string, example: 'ongoing', nullable: true },
              status: { type: :string, example: 'ongoing',
                        description: 'The row\'s own status: completed, ongoing, coming_soon, to_be_decided' },
              status_text: { type: :string, example: 'Ongoing' },
              status_icon: { type: :string, example: '/assets/icons/auctions/ongoing.svg' },
              date: { type: :string, example: 'Fri, Dec 12, 18:00', nullable: true },
              deadline: { type: :string, format: :'date-time', nullable: true },
              base_date: { type: :string, example: 'Early January', nullable: true,
                           description: 'Free text an admin writes when there is no deadline yet' },
              rounds_started_at: { type: :string, format: :'date-time', nullable: true },
              rounds_finished_at: { type: :string, format: :'date-time', nullable: true },
              drops_started_at: { type: :string, format: :'date-time', nullable: true,
                                  description: 'Five days before the deadline, on a dropping row' },
              arrow_icon: { type: :string, example: '/assets/icons/arrow_right_link.svg' }
            },
            required: %w[auction_id kind href icon icon_active title item_status transfers transfers_count
                         status status_text status_icon]
          },
          match: {
            type: :object,
            description: 'One match of a fanta round: the two sides with their lineups, and ' \
                         'the strip of the round\'s other matches. Everything a lineup would ' \
                         'give away - the players, the score, the goals, even the formation - ' \
                         'is absent until the round reaches its deadline.',
            properties: {
              id: { type: :integer, example: 102_603 },
              deadlined: { type: :boolean, example: true,
                           description: 'The round is locked, postponed or closed, so lineups are public' },
              tour: {
                type: :object,
                properties: {
                  id: { type: :integer, example: 25_522 },
                  number: { type: :integer, example: 3 },
                  status: { type: :string, example: 'closed' },
                  deadline: { type: :string, format: :'date-time', nullable: true },
                  league_id: { type: :integer, example: 807 },
                  national: { type: :boolean, example: false },
                  fanta: { type: :boolean, example: false }
                },
                required: %w[id number status league_id national fanta]
              },
              host: { '$ref' => '#/components/schemas/match_side' },
              guest: { '$ref' => '#/components/schemas/match_side' },
              round_matches: {
                type: :array,
                items: { '$ref' => '#/components/schemas/match_strip' }
              }
            },
            required: %w[id deadlined tour host guest round_matches]
          },
          match_side: {
            type: :object,
            properties: {
              team: { '$ref' => '#/components/schemas/team_slim_coded' },
              score: { type: :number, example: 83.8, nullable: true },
              goals: { type: :integer, example: 2, nullable: true },
              players_with_score: { type: :integer, example: 11, nullable: true,
                                    description: 'Starters already carrying a rating, out of eleven' },
              module_name: { type: :string, example: '4-3-3', nullable: true },
              defence_bonus: { type: :integer, example: 1, nullable: true,
                               description: 'The 0-5 bonus the defenders\' average rating earned' },
              starters: { type: :array, items: { '$ref' => '#/components/schemas/match_player' } },
              subs: { type: :array, items: { '$ref' => '#/components/schemas/match_player' } },
              not_in_squad: { type: :array, items: { '$ref' => '#/components/schemas/match_player' },
                              description: 'Named in the lineup but left out of the matchday squad' }
            },
            required: %w[team starters subs not_in_squad]
          },
          match_player: {
            type: :object,
            properties: {
              id: { type: :integer, example: 4_606_117 },
              player: {
                type: :object,
                properties: {
                  id: { type: :integer, example: 1125 },
                  name: { type: :string, example: 'Karius', description: 'Surname only' },
                  full_name: { type: :string, example: 'Karius Loris' },
                  avatar_path: { type: :string, nullable: true },
                  club_name: { type: :string, example: 'Schalke 04', nullable: true },
                  national_team_name: { type: :string, example: 'Germany', nullable: true }
                },
                required: %w[id name full_name]
              },
              kit_path: { type: :string, nullable: true },
              positions: { type: :array, items: { type: :string }, example: ['CB'],
                           description: 'The positions he is fielded in, not the ones he holds' },
              player_positions: { type: :array, items: { type: :string }, example: %w[DM CM],
                                  description: 'The positions he holds, whether or not he is fielded in one' },
              position_malus: { type: :boolean, example: false },
              status: { type: :string, example: 'scored',
                        enum: %w[scored pending absent not_played unspecified],
                        description: 'scored: the rating stands. pending: live, awaiting a rating. ' \
                                     'absent: live, left out of the real squad. not_played: his club ' \
                                     'played without him. unspecified: his club has not played yet' },
              fixture: {
                type: :object, nullable: true,
                description: "His club's own match this round, sent only while it is unplayed",
                properties: {
                  home: { type: :boolean, example: true },
                  opponent: {
                    type: :object,
                    properties: {
                      id: { type: :integer, example: 42 },
                      code: { type: :string, example: 'OSA', nullable: true },
                      name: { type: :string, example: 'Osasuna', nullable: true }
                    },
                    required: %w[id]
                  }
                },
                required: %w[home opponent]
              },
              score: { type: :number, example: 7.6, description: 'The rating before bonuses' },
              total_score: { type: :number, example: 9.6,
                             description: 'The rating with bonuses, cleansheet and position malus applied' },
              live: { type: :boolean, example: false },
              subs_status: { type: :string, example: 'initial',
                             enum: %w[initial get_out get_in not_in_squad] },
              slot: {
                type: :object, nullable: true,
                description: 'The pitch square he occupies; absent for a substitute',
                properties: {
                  location: { type: :string, example: 'd1',
                              description: 'Column a-g and row 1-5 of the formation grid' },
                  positions: { type: :array, items: { type: :string }, example: ['GK'],
                               description: 'Classic codes: GK, CB, LB, RB, WB, DM, CM, AM, W, FW, ST' }
                },
                required: %w[location positions]
              },
              bonuses: {
                type: :object,
                properties: {
                  goals: { type: :integer, example: 1 },
                  assists: { type: :integer, example: 0 },
                  scored_penalty: { type: :integer, example: 0 },
                  failed_penalty: { type: :integer, example: 0 },
                  missed_goals: { type: :integer, example: 1 },
                  missed_penalty: { type: :integer, example: 0 },
                  caught_penalty: { type: :integer, example: 0 },
                  conceded_penalty: { type: :integer, example: 0 },
                  penalties_won: { type: :integer, example: 0 },
                  own_goals: { type: :integer, example: 0 },
                  saves: { type: :integer, example: 5 },
                  yellow_card: { type: :boolean, example: false },
                  red_card: { type: :boolean, example: false },
                  cleansheet: { type: :boolean, example: false }
                },
                required: %w[goals assists scored_penalty failed_penalty missed_goals
                             missed_penalty caught_penalty conceded_penalty penalties_won
                             own_goals saves yellow_card red_card cleansheet]
              }
            },
            required: %w[id player positions player_positions position_malus status score
                         total_score live subs_status bonuses]
          },
          match_strip: {
            type: :object,
            description: 'One match of the same round, for the bar above the page.',
            properties: {
              id: { type: :integer, example: 102_600 },
              current: { type: :boolean, example: false },
              host: { '$ref' => '#/components/schemas/match_strip_side' },
              guest: { '$ref' => '#/components/schemas/match_strip_side' }
            },
            required: %w[id current host guest]
          },
          match_strip_side: {
            type: :object,
            properties: {
              team: { '$ref' => '#/components/schemas/team_slim_coded' },
              score: { type: :number, example: 89.5, nullable: true },
              goals: { type: :integer, example: 3, nullable: true }
            },
            required: %w[team]
          },
          tournament: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              icon: { type: :string, example: '🇮🇹', nullable: true },
              logo: { type: :string, example: '/assets/path/italy.png', nullable: true },
              mantra_format: { type: :boolean, example: true, description: 'true for Mantra, false for national and eurocup leagues' },
              name: { type: :string, example: 'Italy' },
              short_name: { type: :string, example: 'Italy', nullable: true },
              clubs: { type: :array, items: { '$ref' => '#/components/schemas/club' }, nullable: true }
            },
            required: %w[id name]
          },
          round_players_meta: {
            type: :object,
            description: 'What the round players page draws its filters from: the round itself, ' \
                         'the leagues playing it, and the clubs with a player in it.',
            properties: {
              tournament_name: { type: :string, example: 'Serie A' },
              number: { type: :integer, example: 14 },
              national: { type: :boolean, example: false, description: 'A round of national teams' },
              fanta: { type: :boolean, example: false },
              deadlined: { type: :boolean, example: true, nullable: true,
                           description: 'Null when the round has no tour yet' },
              leagues: {
                type: :array,
                items: {
                  type: :object,
                  properties: {
                    id: { type: :integer, example: 689 },
                    name: { type: :string, example: 'D1 | Wuppertal' }
                  }
                }
              },
              clubs: { type: :array, items: { '$ref' => '#/components/schemas/round_filter_club' } }
            },
            required: %w[tournament_name number national fanta leagues clubs]
          },
          round_filter_club: {
            type: :object,
            description: 'One entry of the club filter: a club, or a national team on a national round.',
            properties: {
              id: { type: :integer, example: 26 },
              name: { type: :string, example: 'Juventus' },
              logo_path: { type: :string, example: 'https://aws.com/clubs/juventus.png', nullable: true },
              flag_code: { type: :string, example: 'ua', nullable: true,
                           description: 'National rounds only; the club rows carry a logo instead' }
            },
            required: %w[id name]
          },
          round_player_stats: {
            type: :object,
            description: 'One player of a tournament round, with what he scored in it.',
            properties: {
              id: { type: :integer, example: 1_343_899, description: 'Round player id, not player id' },
              player_id: { type: :integer, example: 967 },
              name: { type: :string, example: 'Junqueira', description: 'Surname only' },
              first_name: { type: :string, example: 'Joao', nullable: true },
              avatar_path: { type: :string, example: 'https://aws.com/player_avatars/joao.png', nullable: true },
              kit_path: { type: :string, example: 'https://aws.com/kits/club_small/chelsea.png', nullable: true },
              position_classic_arr: { type: :array, items: { type: :string, example: 'ST' } },
              position_ital_arr: { type: :array, items: { type: :string, example: 'Pc' } },
              club: { '$ref' => '#/components/schemas/club' },
              base_score: { type: :string, example: '9.6', nullable: true,
                            description: 'The rating before bonuses' },
              result_score: { type: :string, example: '15.6', nullable: true,
                              description: 'The rating with bonuses, which is what the round is ranked on' },
              appearances: { type: :integer, example: 3, nullable: true,
                             description: 'Fanta rounds only, and only once the round is deadlined' },
              main_appearances: { type: :integer, example: 2, nullable: true },
              nationality: { type: :string, example: 'br', nullable: true,
                             description: 'National rounds only. A flag-icons code, not a country name' },
              picked: { type: :string, example: 'main', nullable: true,
                        description: "The signed-in manager's own lineup: main, bench, or absent" },
              team: {
                type: :object,
                nullable: true,
                description: 'Who owns him in the league named by filter[league_id]. Mantra only.',
                properties: {
                  id: { type: :integer, example: 97 },
                  name: { type: :string, example: 'FC MZ' },
                  logo_path: { type: :string, example: 'https://aws.com/teams/fcmz.png', nullable: true }
                }
              }
            },
            required: %w[id player_id name]
          },
          tour_side: {
            type: :object,
            description: 'One side of a round match: the team, whether it has a lineup, and its score once the round is under way',
            properties: {
              id: { type: :integer, example: 123 },
              code: { type: :string, example: 'MIL', nullable: true },
              human_name: { type: :string, example: 'Rossoneri', nullable: true },
              logo_path: { type: :string, example: 'https://aws.com/assets/path/team.png' },
              lineup_set: { type: :boolean, example: true, description: 'Whether the manager has fielded an eleven' },
              score: { type: :number, example: 89.5, nullable: true, description: 'Null until the round is locked' },
              goals: { type: :integer, example: 3, nullable: true, description: 'Null until the round is locked' },
              played: { type: :integer, example: 7, nullable: true,
                        description: 'How many of the eleven already have a score; null until the round is locked' }
            },
            required: %w[id lineup_set]
          },
          tour_match: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              host: { '$ref' => '#/components/schemas/tour_side' },
              guest: { '$ref' => '#/components/schemas/tour_side' }
            },
            required: %w[id host guest]
          },
          tour_base: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              number: { type: :integer, example: 17 },
              status: { type: :string, example: 'locked',
                        description: 'Available values: inactive, set_lineup, locked, closed, postponed' },
              league_id: { type: :integer, example: 321 },
              deadline: { type: :string, format: :date_time, nullable: true }
            },
            required: %w[id number status]
          },
          tour: {
            type: :object,
            properties: {
              id: { type: :integer, example: 123 },
              number: { type: :integer, example: 17 },
              status: { type: :string, example: 'locked',
                        description: 'Available values: inactive, set_lineup, locked, closed, postponed' },
              league_id: { type: :integer, example: 321 },
              deadline: { type: :string, format: :'date-time', nullable: true },
              tournament_round_id: { type: :integer, example: 456 },
              prev_tour_id: { type: :integer, example: 122, nullable: true },
              next_tour_id: { type: :integer, example: 124, nullable: true },
              fanta: { type: :boolean, example: false,
                       description: 'A fanta round is a different page: fixtures and squads in ' \
                                    'place of the pairings, and leaders in place of the table' },
              matches: { type: :array, items: { '$ref' => '#/components/schemas/tour_match' },
                         description: 'The head-to-head pairings of the league. Empty in a fanta ' \
                                      'league, which has no pairings.' },
              fixtures: { type: :array, items: { '$ref' => '#/components/schemas/tour_fixture' },
                          description: 'The real-world matches of the round. Filled for a fanta ' \
                                       'tour, where they are the page itself; empty for a mantra ' \
                                       'one, which carries them in the stats tail instead.' },
              lineups: { type: :array, items: { '$ref' => '#/components/schemas/tour_lineup' },
                         description: 'Fanta only: every squad of the league, ranked by score once ' \
                                      'the deadline has passed.' }
            },
            required: %w[id number status fanta matches fixtures lineups]
          },
          tour_club: {
            type: :object,
            description: 'A real-world club, as a fixture row or a standings row names it. ' \
                         'A national-team round sends its teams through here as well, with a ' \
                         'flag_code in place of the crest.',
            properties: {
              id: { type: :integer, example: 55 },
              code: { type: :string, example: 'MIL' },
              name: { type: :string, example: 'Milan' },
              logo_path: { type: :string, example: 'https://aws.com/assets/path/club.png', nullable: true,
                           description: 'Null for a national team' },
              flag_code: { type: :string, example: 'ita', nullable: true,
                           description: 'Set only for a national team, for the flag icon' }
            },
            required: %w[id code name]
          },
          tour_best_pick: {
            type: :object,
            description: 'A player somebody in this league actually fielded this round. ' \
                         'Scored with the lineup bonuses and maluses applied, so the figure ' \
                         'differs from the same player row in round_player_stats.',
            properties: {
              id: { type: :integer, example: 987, description: 'Match player id, not the player id' },
              player_id: { type: :integer, example: 123 },
              name: { type: :string, example: 'Leao', description: 'Surname only' },
              first_name: { type: :string, example: 'Rafael', nullable: true },
              avatar_path: { type: :string, example: 'https://aws.com/assets/path/player.png' },
              kit_path: { type: :string, example: 'https://aws.com/assets/path/kit.png' },
              score: { type: :number, example: 9.5 },
              club: { '$ref' => '#/components/schemas/tour_club', nullable: true,
                      description: 'The club he plays for, for the mark beside his name' },
              team: {
                type: :object,
                description: 'The squad that fielded him',
                properties: {
                  id: { type: :integer, example: 321 },
                  name: { type: :string, example: 'Rossoneri' },
                  logo_path: { type: :string, example: 'https://aws.com/assets/path/team.png' }
                },
                required: %w[id name]
              }
            },
            required: %w[id player_id name score team]
          },
          tour_fixture: {
            type: :object,
            description: 'A real-world match of the tournament round the tour is built on',
            properties: {
              id: { type: :integer, example: 777 },
              host: { '$ref' => '#/components/schemas/tour_club' },
              guest: { '$ref' => '#/components/schemas/tour_club' },
              host_score: { type: :integer, example: 2, nullable: true, description: 'Null before kick-off' },
              guest_score: { type: :integer, example: 1, nullable: true, description: 'Null before kick-off' },
              status: { type: :string, example: 'finished',
                        description: 'Available values: scheduled, live, finished' },
              live_minute: { type: :integer, example: 67, nullable: true, description: 'Set only while live' },
              kickoff_at: { type: :string, format: :date_time, nullable: true,
                            description: 'Null when the fixture has no date or time yet' },
              kickoff_time: { type: :string, example: '19:30', nullable: true,
                              description: 'The bare kick-off time, shown when there is no date ' \
                                           'to build kickoff_at from' }
            },
            required: %w[id host guest status]
          },
          tour_lineup: {
            type: :object,
            description: 'One squad of a fanta league on this round: who has set a lineup, and ' \
                         'what it scored once the round is over',
            properties: {
              team: {
                type: :object,
                properties: {
                  id: { type: :integer, example: 321 },
                  name: { type: :string, example: 'Rossoneri' },
                  logo_path: { type: :string, example: 'https://aws.com/assets/path/team.png' }
                },
                required: %w[id name]
              },
              lineup_id: { type: :integer, example: 654, nullable: true,
                           description: 'Null when the squad fielded nobody this round' },
              score: { type: :number, example: 72.5, nullable: true,
                       description: 'Null before the deadline, and for a squad with no lineup' }
            },
            required: %w[team]
          },
          tour_standing: {
            type: :object,
            description: 'One row of the tournament table for the season the round belongs to',
            properties: {
              position: { type: :integer, example: 1 },
              zone_color: { type: :string, example: '#2ad572',
                            description: 'Empty when the row sits in no promotion or relegation zone' },
              club: { '$ref' => '#/components/schemas/tour_club', nullable: true,
                      description: 'Null when the table lists a club we do not carry' },
              display_name: { type: :string, example: 'Milan',
                              description: 'The club name, or the raw source name when club is null' },
              played: { type: :integer, example: 17 },
              wins: { type: :integer, example: 12 },
              draws: { type: :integer, example: 3 },
              losses: { type: :integer, example: 2 },
              goals_for: { type: :integer, example: 35 },
              goals_against: { type: :integer, example: 14 },
              points: { type: :integer, example: 39 },
              live_result: { type: :string, example: 'win', nullable: true,
                             description: 'Available values: win, draw, loss. Set only while this club plays' }
            },
            required: %w[position display_name played wins draws losses points]
          },
          tour_stats: {
            type: :object,
            description: 'The blocks below the round fixtures. Each is empty when the round ' \
                         'has nothing to show: best picks before the deadline or outside a ' \
                         'mantra league, standings for a tournament we hold no table for.',
            properties: {
              tournament: {
                type: :object,
                description: 'The competition the fixtures belong to, as the block above them reads',
                properties: {
                  id: { type: :integer, example: 3 },
                  name: { type: :string, example: 'Serie A', description: 'The short name where there is one' },
                  icon: { type: :string, example: '🇮🇹', nullable: true }
                },
                required: %w[id name]
              },
              round_number: { type: :integer, example: 17,
                              description: 'The matchday of the competition, which need not be the tour number' },
              best_picks: { type: :array, items: { '$ref' => '#/components/schemas/tour_best_pick' } },
              fixtures: { type: :array, items: { '$ref' => '#/components/schemas/tour_fixture' } },
              standings: { type: :array, items: { '$ref' => '#/components/schemas/tour_standing' } }
            },
            required: %w[tournament round_number best_picks fixtures standings]
          }
        }
      }
    }
  }

  # Specify the format of the output Swagger file when running 'rswag:specs:swaggerize'.
  # The openapi_specs configuration option has the filename including format in
  # the key, this may want to be changed to avoid putting yaml in json files.
  # Defaults to json. Accepts ':json' and ':yaml'.
  config.openapi_format = :yaml
end
