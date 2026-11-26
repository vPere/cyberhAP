# ---------- finalize ----------
{
  /system script add name=hap-info comment="hap metadata" \
      source=":put \"profile=@@PROFILE@@ build=@@BUILD_ID@@\""
  :do { /system note set show-at-login=yes note="hAP profile: @@PROFILE@@ (build @@BUILD_ID@@). Toggles: /system script print" } on-error={}
  :if ([:len [/user find name="@@ADMIN_USER@@"]] > 0) do={
    :do { /user disable [find name="admin"] } on-error={}
  }
  :do { /file remove [find name~"hap-profile.rsc\$"] } on-error={}
  :log info "hap: profile @@PROFILE@@ applied OK (build @@BUILD_ID@@)"
}
