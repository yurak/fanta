import { useEffect, useState } from "react";
import cn from "classnames";
import { useTranslation } from "react-i18next";
import Skeleton from "react-loading-skeleton";
import {
  DndContext, DragEndEvent, KeyboardSensor, PointerSensor, closestCenter, useSensor, useSensors,
} from "@dnd-kit/core";
import {
  SortableContext, arrayMove, sortableKeyboardCoordinates, useSortable, verticalListSortingStrategy,
} from "@dnd-kit/sortable";
import { CSS } from "@dnd-kit/utilities";
import PageLayout from "@/layouts/PageLayout";
import ArrowLeft from "@/assets/icons/arrow_left.svg";
import Button from "@/ui/Button";
import EmptyState from "@/ui/EmptyState";
import { useTeamOrder, useSaveTeamOrder } from "@/api/query/useTeamOrder";
import { ITeamOrderRow } from "@/interfaces/TeamOrder";
import styles from "./TeamOrder.module.scss";

// The drag listeners sit on the handle alone. Put them on the whole row and `touch-action: none`
// goes with them, which on a phone means the list can no longer be scrolled by touching it.
const Row = ({ row }: { row: ITeamOrderRow }) => {
  const { t } = useTranslation();
  const { attributes, listeners, setNodeRef, transform, transition, isDragging } = useSortable({ id: row.id });

  return (
    <div
      ref={setNodeRef}
      className={cn(styles.row, isDragging && styles.rowDragging)}
      style={{ transform: CSS.Transform.toString(transform), transition }}
    >
      <img className={styles.logo} src={row.logo} alt="" />
      <div className={styles.names}>
        <div className={styles.team}>{row.team_name}</div>
        <div className={styles.league}>{row.league_name ?? t("team_order.no_league")}</div>
      </div>
      {row.league_type && (
        <span className={cn(styles.type, row.league_type === "fanta" && styles.typeFanta)}>
          {row.league_type}
        </span>
      )}
      {row.tournament_logo && (
        <img
          className={styles.flag}
          src={row.tournament_logo}
          title={row.tournament_name ?? undefined}
          alt={row.tournament_name ?? ""}
        />
      )}
      <button type="button" className={styles.handle} {...attributes} {...listeners}>
        <span aria-hidden>⠿</span>
      </button>
    </div>
  );
};

const TeamOrder = () => {
  const { t } = useTranslation();
  const { data, isLoading } = useTeamOrder();
  const save = useSaveTeamOrder();
  const [rows, setRows] = useState<ITeamOrderRow[]>([]);
  const backPath = data?.meta.back_path;

  useEffect(() => {
    if (data) setRows(data.data);
  }, [data]);

  // A short press must still scroll the page rather than pick a row up, hence the distance before
  // a drag starts. The keyboard sensor is what makes the list reorderable without a pointer.
  const sensors = useSensors(
    useSensor(PointerSensor, { activationConstraint: { distance: 8 } }),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  );

  const handleDragEnd = ({ active, over }: DragEndEvent) => {
    if (!over || active.id === over.id) return;

    const from = rows.findIndex((row) => row.id === active.id);
    const to = rows.findIndex((row) => row.id === over.id);
    if (from === -1 || to === -1) return;

    // Moved on screen first and saved after: the order is the manager's, and waiting for a round
    // trip before showing it makes a drag feel like it failed.
    const next = arrayMove(rows, from, to);
    setRows(next);
    save.mutate(next.map((row) => row.id));
  };

  if (isLoading) {
    return (
      <PageLayout>
        <Skeleton height={64} count={4} style={{ marginBottom: 8 }} />
      </PageLayout>
    );
  }

  return (
    <PageLayout>
      {/* Arrow and title are one link, the way every other sub-page on the site opens. */}
      {backPath ? (
        <a className={styles.header} href={backPath}>
          <ArrowLeft className={styles.back} />
          <span className={styles.title}>{t("team_order.title")}</span>
        </a>
      ) : (
        <div className={styles.header}>
          <span className={styles.title}>{t("team_order.title")}</span>
        </div>
      )}
      <div className={styles.subtitle}>{t("team_order.subtitle")}</div>
      {rows.length < 2 ? (
        <EmptyState
          title={t(rows.length === 0 ? "team_order.no_teams" : "team_order.nothing_to_sort")}
          actions={rows.length === 0
            ? <Button href="/joins">{t("team_order.join")}</Button>
            : undefined}
        />
      ) : (
        <DndContext sensors={sensors} collisionDetection={closestCenter} onDragEnd={handleDragEnd}>
          <SortableContext items={rows.map((row) => row.id)} strategy={verticalListSortingStrategy}>
            <div className={styles.rows}>
              {rows.map((row) => <Row key={row.id} row={row} />)}
            </div>
          </SortableContext>
        </DndContext>
      )}
    </PageLayout>
  );
};

export default TeamOrder;
