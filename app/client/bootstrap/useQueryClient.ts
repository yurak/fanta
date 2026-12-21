import { useState } from "react";
import { QueryClient, QueryKey, defaultShouldDehydrateQuery } from "@tanstack/react-query";
import { createSyncStoragePersister } from "@tanstack/query-sync-storage-persister";
import { PersistQueryClientOptions } from "@tanstack/react-query-persist-client";
import packageJson from "../../../package.json";

// The persisted cache is keyed by query, not by account, and it outlives a sign-out: whatever the
// last manager loaded is restored for whoever opens the app next in that browser. For queries that
// answer "what does THIS manager have" that is the previous person's data on first paint, so they
// are kept out of localStorage and refetched instead.
const PER_USER_KEYS = ["dashboard", "wishlists", "wishlist"];

const isPerUser = (queryKey: QueryKey) =>
  typeof queryKey[0] === "string" && PER_USER_KEYS.includes(queryKey[0]);

export const useQueryClient = () => {
  const [queryClient] = useState(
    new QueryClient({
      defaultOptions: {
        queries: {
          staleTime: 1000 * 60 * 10, // 10 minutes
          refetchOnWindowFocus: false,
        },
      },
    })
  );

  const [persistOptions] = useState<Omit<PersistQueryClientOptions, "queryClient">>({
    persister: createSyncStoragePersister({
      storage: typeof window !== "undefined" ? window.localStorage : null,
    }),
    maxAge: 1000 * 60 * 60 * 24, // 1 day
    buster: packageJson.version,
    dehydrateOptions: {
      shouldDehydrateQuery: (query) => defaultShouldDehydrateQuery(query) && !isPerUser(query.queryKey),
    },
  });

  return {
    queryClient,
    persistOptions,
  };
};
