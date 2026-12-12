import axios from "axios";
import { useQuery } from "@tanstack/react-query";
import { IDashboardMeta, IDashboardRow } from "@/interfaces/Dashboard";

interface IDashboardResponse {
  data: IDashboardRow[],
  meta: IDashboardMeta,
}

export const dashboardKey = ["dashboard"];

// Deadlines and "is the lineup in" are the whole point of the page, and a tour opens or locks
// between two visits, so every mount revalidates instead of trusting the cached copy. The query is
// also kept out of the localStorage persister (useQueryClient) — it is per-account.
export const useDashboard = () => {
  return useQuery({
    queryKey: dashboardKey,
    staleTime: 0,
    queryFn: async ({ signal }) =>
      (await axios.get<IDashboardResponse>("/dashboard", { signal })).data,
  });
};
