'use client'

import { createContext, useContext, type ReactNode } from 'react'

/**
 * Moves one row to another ecosystem, or (with `dryRun`) reports what would move, as per-table
 * counts. The backend's move is an admin route, so this package does not call it: a site that
 * wants the data browser's Move action supplies the call through `CrudMoveProvider` (the admin
 * client's `moveRowToEcosystem` fits this type).
 */
export type CrudMover = (input: {
  schema: string
  table: string
  id: string
  target: string
  dryRun: boolean
}) => Promise<{ moved: Record<string, number> }>

const CrudMoveContext = createContext<CrudMover | null>(null)

/** Offers the data browser's Move action, carried out by `mover`. With no provider there is no action. */
export function CrudMoveProvider({ mover, children }: { mover: CrudMover; children: ReactNode }) {
  return <CrudMoveContext.Provider value={mover}>{children}</CrudMoveContext.Provider>
}

/** The mover a site supplied, or null when none did (the Move action is then not offered). */
export function useCrudMover(): CrudMover | null {
  return useContext(CrudMoveContext)
}
