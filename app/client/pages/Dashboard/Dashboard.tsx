import cn from "classnames";
import { useTranslation } from "react-i18next";
import Skeleton from "react-loading-skeleton";
import PageLayout from "@/layouts/PageLayout";
import EmptyState from "@/ui/EmptyState";
import { useDashboard } from "@/api/query/useDashboard";
import { AuctionState, IDashboardAuction, IDashboardRow, IDashboardTour } from "@/interfaces/Dashboard";
import styles from "./Dashboard.module.scss";

// Deadlines arrive as instants and are shown in the zone the manager set on his profile, which is
// what the rest of the app and the Telegram version of this page do — not in the browser's, which
// changes under him when he travels and ignores the setting entirely. An unknown zone makes Intl
// throw, so a bad value falls back to the browser rather than taking the page down.
const formatDeadline = (iso: string, locale: string, timeZone: string) => {
  const options: Intl.DateTimeFormatOptions = {
    weekday: "short", month: "short", day: "numeric", hour: "2-digit", minute: "2-digit", hour12: false,
  };

  try {
    return new Date(iso).toLocaleString(locale, { ...options, timeZone });
  } catch {
    return new Date(iso).toLocaleString(locale, options);
  }
};

// A lineup only answers a question while the tour is open or being played: before a tour opens
// there is nothing to set, and once the league is over the badge is noise.
const LINEUP_STATES = ["open", "in_play"];

const TourBlock = ({ tour, timeZone }: { tour: IDashboardTour | null, timeZone: string }) => {
  const { t, i18n } = useTranslation();

  if (!tour) return <div className={styles.blockEmpty}>{t("dashboard.tour_none")}</div>;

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

const AuctionBlock = ({ auction, timeZone }: { auction: IDashboardAuction | null, timeZone: string }) => {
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
          <span className={styles.blockState}>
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
const headStyle = (tour: IDashboardTour | null) => {
  if (!tour) return undefined;
  if (tour.state === "in_play") return styles.headPlaying;
  if (tour.state !== "open") return undefined;

  return tour.lineup_set ? styles.headReady : styles.headAction;
};

const LeagueCard = ({ row, timeZone }: { row: IDashboardRow, timeZone: string }) => (
  <div className={styles.card}>
    <a className={cn(styles.cardHead, headStyle(row.tour))} href={row.league.path}>
      <img className={styles.cardLogo} src={row.league.logo} alt="" />
      <div className={styles.cardName}>{row.league.name}</div>
      <div className={styles.cardTeam}>{row.team.name}</div>
    </a>
    <TourBlock tour={row.tour} timeZone={timeZone} />
    <AuctionBlock auction={row.auction} timeZone={timeZone} />
  </div>
);

// Ordered by what the manager can still act on, not by the clock — that order is decided in
// Managers::Dashboard and the page keeps it as given.
const Dashboard = () => {
  const { t } = useTranslation();
  const { data, isLoading } = useDashboard();
  const rows = data?.data;
  const timeZone = data?.meta?.time_zone ?? "";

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
        <EmptyState title={t("dashboard.empty_title")} description={t("dashboard.empty_text")} />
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
