"use client";

// Root error boundary (replaces the root layout on crash): reports to GlitchTip +
// renders its own minimal page. Shared — edit GlobalError, not this file.
import { GlobalError } from "@adh-sdk/adh/layout";

export default GlobalError;
