import cn from "classnames";
import { useTranslation } from "react-i18next";
import Skeleton from "react-loading-skeleton";
import PageLayout from "@/layouts/PageLayout";
import Button from "@/ui/Button";
import EmptyState from "@/ui/EmptyState";
import { useDashboard } from "@/api/query/useDashboard";
import {
  AuctionState, IDashboardAuction, IDashboardMatch, IDashboardRow, IDashboardTeam, IDashboardTour,
  LeagueMode, TourState,
} from "@/interfaces/Dashboard";
import styles from "./Dashboard.module.scss";

// Deadlines arrive as instants and are shown in the zone the manager chose at sign-up, which is
// what the rest of the app and the Telegram version of this page do — not in the browser's, which
// changes under him when he travels and ignores the setting entirely. Intl reads an undefined zone
// as the browser's, which is the right answer for the one render before the payload is in.
const formatDeadline = (iso: string, locale: string, timeZone?: string) =>
  new Date(iso).toLocaleString(locale, {
    weekday: "short", month: "short", day: "numeric", hour: "2-digit", minute: "2-digit", hour12: false,
    timeZone,
  });

// A lineup only answers a question while the tour is open or being played: before a tour opens
// there is nothing to set, and once the league is over the badge is noise.
const LINEUP_STATES = ["open", "in_play", "postponed"];

const TourBlock = ({ tour, timeZone }: { tour: IDashboardTour, timeZone?: string }) => {
  const { t, i18n } = useTranslation();

  const showLineup = LINEUP_STATES.includes(tour.state);

  return (
    <a className={styles.block} href={tour.path}>
      <div className={styles.blockIcon}>⚽️</div>
      <div className={styles.blockBody}>
        <div className={styles.blockTitle}>
          {t("dashboard.tour", { number: tour.number })}
          <span className={styles.blockState}>{t(`dashboard.tour_${tour.state}`)}</span>
        </div>
        {tour.deadline && (
          <div className={styles.blockMeta}>
            {t("dashboard.deadline")}: {formatDeadline(tour.deadline, i18n.language, timeZone)}
          </div>
        )}
      </div>
      {showLineup && (
        <div className={cn(styles.badge, tour.lineup_set ? styles.badgeOk : styles.badgeWarn)}>
          {t(tour.lineup_set ? "dashboard.lineup_set" : "dashboard.lineup_missing")}
        </div>
      )}
    </a>
  );
};

// A score is worth showing once there is one: while the matches are played and after they are.
// Before kickoff the fixture is still worth a line — knowing who you are drawn against is half of
// why the round matters — so the sides show with a "vs" between them, not a 0:0 meaning "not
// started".
const SCORE_STATES = ["in_play", "postponed", "finished"];

const formatScore = (score: number | null) => (score === null ? "–" : score.toFixed(1));

// How many of the eleven already have a score, the way the tour page writes it beside the total.
// It answers "is this score finished or still coming", so it is worth nothing once the round is
// over and every player has played: only a round being scored shows it.
const PLAYED_STATES = ["in_play", "postponed"];

// The tour page and the match page both hang the count on the OUTER side of the score, away from
// the goals box in the middle (`round-match-scores-count` comes before the host total and after
// the guest one), so the two counts mirror each other rather than both leaning the same way.
const Played = ({ count, show, side = "after" }: {
  count: number | null, show: boolean, side?: "before" | "after",
}) => (
  show && count !== null
    ? <span className={cn(styles.matchPlayed, side === "before" && styles.matchPlayedBefore)}>{count}</span>
    : null
);

// The tour page marks the top three of a fanta round with a medal instead of a number, and a
// manager who has seen it there looks for the same thing here (ApplicationHelper#position_number).
const MEDALS = ["🥇", "🥈", "🥉"];

const positionLabel = (position: number) => MEDALS[position - 1] ?? position;

// A fanta round has no fixture: everyone is ranked against everyone, so the row is the tour page's
// own fanta row — place on the left, then the team, then the score out at the right edge
// (`.lineup-team-position` / `.lineup-result` in tours.scss).
const FantaRow = ({ match, team, showPlayed }: {
  match: IDashboardMatch, team: IDashboardTeam, showPlayed: boolean,
}) => (
  <div className={cn(styles.match, styles.matchSolo)}>
    <div className={styles.matchPosition}>{match.position ? positionLabel(match.position) : null}</div>
    <div className={styles.matchTeam}>
      <img className={styles.matchLogo} src={team.logo} alt="" />
      <span className={styles.matchCode}>{team.code}</span>
    </div>
    <div className={styles.matchScore}>
      {formatScore(match.my_score)}
      <Played count={match.my_played} show={showPlayed} />
    </div>
  </div>
);

// Drawn the way the tour page draws a fixture, so the same match reads the same in both places:
// the two sides facing each other with the goals between them in a filled box. Short team codes
// rather than full names, which is what the mobile tour page does and for the same reason — a card
// in this grid is no wider than a phone.
const MatchBlock = ({ match, team, tourState, mode }: {
  match: IDashboardMatch | null, team: IDashboardTeam, tourState?: TourState, mode: LeagueMode,
}) => {
  if (!match) return null;

  const showScore = SCORE_STATES.includes(tourState ?? "");
  const showPlayed = PLAYED_STATES.includes(tourState ?? "");

  // Fanta before kickoff has no place and no score yet, so the row would say nothing. The mode
  // decides this, not a missing opponent: a mantra manager with no fixture this round has nothing
  // to draw either, and drawing him a fanta row would invent a ranking his league does not keep.
  if (mode === "fanta") {
    return showScore ? <FantaRow match={match} team={team} showPlayed={showPlayed} /> : null;
  }
  if (!match.opponent) return null;

  const body = (
    <>
      <div className={styles.matchTeam}>
        <img className={styles.matchLogo} src={team.logo} alt="" />
        <span className={styles.matchCode}>{team.code}</span>
      </div>
      <div className={styles.matchMiddle}>
        {showScore ? (
          <>
            <span className={styles.matchScore}>
              <Played count={match.my_played} show={showPlayed} side="before" />
              {formatScore(match.my_score)}
            </span>
            <div className={cn(styles.matchGoals, tourState === "finished" && styles.matchGoalsDone)}>
              <span>{match.my_goals ?? 0}</span>
              <span>{match.opponent_goals ?? 0}</span>
            </div>
            <span className={styles.matchScore}>
              {formatScore(match.opponent_score)}
              <Played count={match.opponent_played} show={showPlayed} />
            </span>
          </>
        ) : (
          // Literal, like the tour page writes it (`_round_matches`, `_mob_mantra_matches`) — not
          // an untranslated string. Ukrainian managers read "vs" there already, and the one word
          // that would translate it, "проти", does not fit a slot this narrow.
          <span className={styles.matchVs}>vs</span>
        )}
      </div>
      <div className={cn(styles.matchTeam, styles.matchTeamGuest)}>
        <span className={styles.matchCode}>{match.opponent.code}</span>
        <img className={styles.matchLogo} src={match.opponent.logo} alt="" />
      </div>
    </>
  );

  return match.path
    ? <a className={styles.match} href={match.path}>{body}</a>
    : <div className={styles.match}>{body}</div>;
};

const auctionState = (auction: IDashboardAuction) =>
  auction.state === "bids" && !auction.round_number
    ? "dashboard.auction_bids_pending"
    : `dashboard.auction_${auction.state}`;

// The three states that mean the auction is open RIGHT NOW, which nothing on the card said before:
// the state line reads much the same whether an auction runs tonight or in February. Colours and
// wording are the tour page's own auction badges (nav_panel.scss `.auction-badge` / `.live-badge`),
// so the same auction looks the same wherever the manager meets it — and blind bids and a live
// auction share one badge here because they share it there. It is deliberately not a traffic light
// like the lineup badge: the dashboard cannot tell whether this manager has already sold or bid,
// so it reports the auction, not him.
const RUNNING_BADGES: Partial<Record<AuctionState, { key: string, style: string }>> = {
  sales: { key: "dashboard.auction_badge_sales", style: styles.badgeSales },
  bids: { key: "dashboard.auction_badge_live", style: styles.badgeLive },
  live: { key: "dashboard.auction_badge_live", style: styles.badgeLive },
};

const AuctionBlock = ({ auction, timeZone }: { auction: IDashboardAuction | null, timeZone?: string }) => {
  const { t, i18n } = useTranslation();

  if (!auction) return <div className={styles.blockEmpty}>{t("dashboard.auction_none")}</div>;

  // An undated auction is known only by its planned month — say that rather than invent a date.
  const when = auction.deadline
    ? formatDeadline(auction.deadline, i18n.language, timeZone)
    : auction.month;
  const badge = RUNNING_BADGES[auction.state];

  return (
    <a className={styles.block} href={auction.path}>
      <div className={styles.blockIcon}>🛒</div>
      <div className={styles.blockBody}>
        <div className={styles.blockTitle}>
          {t("dashboard.auction", { number: auction.number })}
          <span className={cn(styles.blockState, styles.blockStateInline)}>
            {auction.state === "bids" && auction.round_number
              ? t("dashboard.auction_bids", { number: auction.round_number })
              : t(auctionState(auction))}
          </span>
        </div>
        {when && (
          <div className={styles.blockMeta}>
            {auction.deadline ? `${t("dashboard.deadline")}: ${when}` : when}
          </div>
        )}
      </div>
      {badge && <div className={cn(styles.badge, badge.style)}>{t(badge.key)}</div>}
    </a>
  );
};

// The head band answers "is anything still on me here" before the card is read: red while the
// lineup is missing and can still be set, green once it is in, blue while the matches are being
// played — nothing can be done then, so that one is deliberately not a traffic-light colour. A tour
// that has not opened, a finished season and a league with no tour keep the neutral head. The
// colour only repeats what the badge already says in words; it never carries the state on its own.
// With two rounds on the card the head answers for the more demanding of them: a missing lineup
// outranks one already in, and either outranks a round that is merely being played.
const headTour = (tours: IDashboardTour[]) =>
  tours.find((tour) => tour.state === "open" && !tour.lineup_set)
  ?? tours.find((tour) => tour.state === "open")
  ?? tours[0]
  ?? null;

const headStyle = (tour: IDashboardTour | null) => {
  if (!tour) return undefined;
  if (tour.state === "in_play" || tour.state === "postponed") return styles.headPlaying;
  if (tour.state !== "open") return undefined;

  return tour.lineup_set ? styles.headReady : styles.headAction;
};

const LeagueCard = ({ row, timeZone }: { row: IDashboardRow, timeZone?: string }) => {
  const { t } = useTranslation();

  return (
    <div className={styles.card}>
      <a className={cn(styles.cardHead, headStyle(headTour(row.tours)))} href={row.league.path}>
        <img className={styles.cardLogo} src={row.league.logo} alt="" />
        <div className={styles.cardName}>{row.league.name}</div>
        <div className={styles.cardTeam}>{row.team.name}</div>
      </a>
      {row.tours.length === 0 && <div className={styles.blockEmpty}>{t("dashboard.tour_none")}</div>}
      {row.tours.map((tour) => (
        <div className={styles.round} key={tour.id}>
          <TourBlock tour={tour} timeZone={timeZone} />
          <MatchBlock match={tour.match} team={row.team} tourState={tour.state} mode={row.league.mode} />
        </div>
      ))}
      {row.league.mode === "mantra" && <AuctionBlock auction={row.auction} timeZone={timeZone} />}
    </div>
  );
};

// Ordered by what the manager can still act on, not by the clock — that order is decided in
// Managers::Dashboard and the page keeps it as given.
const Dashboard = () => {
  const { t } = useTranslation();
  const { data, isLoading } = useDashboard();
  const rows = data?.data;
  const timeZone = data?.meta.time_zone;

  if (isLoading) {
    return (
      <PageLayout>
        <Skeleton height={160} count={3} style={{ marginBottom: 16 }} />
      </PageLayout>
    );
  }

  return (
    <PageLayout>
      <div className={styles.head}>
        <div className={styles.pageTitle}>{t("dashboard.title")}</div>
        <div className={styles.subtitle}>{t("dashboard.subtitle")}</div>
      </div>
      {!rows || rows.length === 0 ? (
        <EmptyState
          title={t("dashboard.empty_title")}
          description={t("dashboard.empty_text")}
          actions={<Button href="/joins">{t("dashboard.empty_action")}</Button>}
        />
      ) : (
        <div className={styles.cards}>
          {rows.map((row) => (
            <LeagueCard key={row.id} row={row} timeZone={timeZone} />
          ))}
        </div>
      )}
    </PageLayout>
  );
};

export default Dashboard;
