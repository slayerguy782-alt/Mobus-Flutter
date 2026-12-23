# MôBus Firestore Security Specification (Phase 0)

## 1. Data Invariants
1. **Identity & Privilege Escalation Guard**: Users can create their own `/users/{uid}` document ONLY with `primaryRole: "parent_guardian"` (unless verified bootstrapped admin). Users cannot modify `primaryRole`, `active`, `schoolId`, `driverId`, or `ownerId` on their own profile.
2. **Admin Trust Anchor**: `isAdmin()` verifies `/admins/{uid}` exists with `email_verified == true`. No personal email addresses are hardcoded in rules or client code.
3. **PII Isolation**: `/users/{uid}`, `/invoices/{id}`, and `/notifications/{id}` are strictly scoped to the owning UID (`resource.data.userUid == request.auth.uid` / `guardianUid == request.auth.uid`) or privileged staff roles.
4. **Staff Scoped Access**: `school_admin` can manage records scoped to their own `schoolId`. `driver` can update GPS telemetry and trip transitions on trips assigned to their `driverId` and append `attendance_events`.
5. **Immutable Audit Trail**: `/audit_logs/{id}` and `/attendance_events/{id}` are append-only (no client `update` or `delete`, except admin cleanup if required).
6. **Public Intake Validation**: `/contract_requests/{id}` allows unauthenticated creation only with strict schema keys, bounded string sizes, and forced `status == 'request_received'`.

## 2. Dirty Dozen Adversarial Payloads
1. **Role Self-Escalation**: Non-admin creates `/users/u1` with `primaryRole: "mobuss_super_admin"`. -> `PERMISSION_DENIED`.
2. **Shadow Field Injection**: User updates `/users/u1` with `{ fullName: "Bob", isVerified: true }`. -> `PERMISSION_DENIED`.
3. **Unverified Admin Spoof**: Token has an `/admins/{uid}` entry, but `email_verified` is `false`. -> `PERMISSION_DENIED`.
4. **Cross-User Profile Read**: User `u1` reads `/users/u2`. -> `PERMISSION_DENIED`.
5. **ID Poisoning**: Write to `/schools/<200-char-invalid-id!@#>`. -> `PERMISSION_DENIED`.
6. **Public Contract Request Status Spoof**: Unauthenticated client creates `/contract_requests/cr1` with `status: "accepted"`. -> `PERMISSION_DENIED`.
7. **Unauthorized Pricing Mutation**: Parent updates `/pricing_configs/default`. -> `PERMISSION_DENIED`.
8. **Cross-User Notification Read**: User `u1` reads `/notifications/n2` where `userUid: "u2"`. -> `PERMISSION_DENIED`.
9. **Audit Log Tampering**: Driver attempts to `update` or `delete` `/audit_logs/l1`. -> `PERMISSION_DENIED`.
10. **Oversized String Poisoning**: Incident created with a 50KB `description`. -> `PERMISSION_DENIED`.
11. **Invoice Amount Tampering**: Parent updates `/invoices/inv1` to set `status: "confirmed"` or `amountAoa: 0`. -> `PERMISSION_DENIED`.
12. **Blanket Unauthenticated Read**: Unauthenticated client lists `/students` or `/users`. -> `PERMISSION_DENIED`.
