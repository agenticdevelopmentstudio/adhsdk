"use client";

// Route-segment error boundary: reports to GlitchTip + shows the themed fallback
// (chrome stays). Shared across all chrome sites — edit RouteError, not this file.
import { RouteError } from "@adh-sdk/adh/layout";

export default RouteError;
