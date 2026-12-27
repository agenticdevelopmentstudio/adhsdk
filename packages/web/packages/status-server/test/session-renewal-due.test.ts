import { describe, it, expect } from 'vitest';
import { SESSION_RENEW_BELOW_MS, SESSION_TTL_MS, sessionRenewalDue } from '../src/storage/ports';

// The sliding session's throttle (cookbook status/service/storage/ports: session-renewal-due).
const DAY = 24 * 60 * 60 * 1000;

describe('sessionRenewalDue', () => {
  const now = Date.UTC(2026, 11, 27, 12, 0, 0);

  it('the lifetime is 30 days and the renewal window half of it', () => {
    expect(SESSION_TTL_MS).toBe(30 * DAY);
    expect(SESSION_RENEW_BELOW_MS).toBe(15 * DAY);
  });

  it('is due with under 15 days left', () => {
    expect(sessionRenewalDue(new Date(now + 10 * DAY), now)).toBe(true);
    expect(sessionRenewalDue(new Date(now + 15 * DAY - 1), now)).toBe(true);
  });

  it('is not due with 15 days or more left', () => {
    expect(sessionRenewalDue(new Date(now + 15 * DAY), now)).toBe(false);
    expect(sessionRenewalDue(new Date(now + 20 * DAY), now)).toBe(false);
    expect(sessionRenewalDue(new Date(now + 30 * DAY), now)).toBe(false);
  });
});
