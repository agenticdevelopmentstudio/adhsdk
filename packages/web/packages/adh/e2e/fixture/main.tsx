/**
 * The host the avatar-menu spec opens: a REAL AvatarMenu in its account mode (`accountHref`, as
 * the admin console mounts it), in a bar across the top of the viewport. The query picks whether
 * there is a session to end:
 *
 *   ?logout=1|0
 *
 * `onLogout` counts its calls into `output[name="signed-out"]`, so the spec can prove Sign out
 * reached it. No app router is mounted, so the name's link navigates as a plain anchor.
 */
import { StrictMode, useState } from "react"
import { createRoot } from "react-dom/client"
import { AvatarMenu } from "../../src/header/AvatarMenu"
import "./fixture.css"

const withLogout = new URLSearchParams(window.location.search).get("logout") !== "0"

function Host() {
  const [signedOut, setSignedOut] = useState(0)
  return (
    <div className="adh-header">
      <output name="signed-out">{signedOut}</output>
      <div className="flex w-full items-center justify-end p-2">
        <AvatarMenu
          user={{ name: "Ada Lovelace", fullName: "Ada Lovelace" }}
          accountHref="/account"
          onLogout={withLogout ? () => setSignedOut((n) => n + 1) : undefined}
        />
      </div>
    </div>
  )
}

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <Host />
  </StrictMode>,
)
