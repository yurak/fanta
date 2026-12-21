import axios from "axios";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { ITeamOrderMeta, ITeamOrderRow } from "@/interfaces/TeamOrder";

interface ITeamOrderResponse {
  data: ITeamOrderRow[],
  meta: ITeamOrderMeta,
}

export const teamOrderKey = ["team_order"];

export const useTeamOrder = () => useQuery({
  queryKey: teamOrderKey,
  staleTime: 0,
  queryFn: async ({ signal }) =>
    (await axios.get<ITeamOrderResponse>("/team_order", { signal })).data,
});

// The whole order is sent, not the one row that moved: the server numbers the list it receives, so
// a half-applied drag cannot leave two leagues claiming the same place.
export const useSaveTeamOrder = () => {
  const queryClient = useQueryClient();

  return useMutation({
    mutationFn: async (teamIds: number[]) =>
      (await axios.put<ITeamOrderResponse>("/team_order", { team_ids: teamIds })).data,
    onSuccess: (response) => queryClient.setQueryData(teamOrderKey, response),
  });
};
