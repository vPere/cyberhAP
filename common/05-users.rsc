# Deploy admin first, so a later failure never locks you out.
{
  :if ([:len [/user find name="@@ADMIN_USER@@"]] = 0) do={
    /user add name="@@ADMIN_USER@@" group=full password="@@ADMIN_PASS@@" comment="hap deploy admin"
  } else={
    /user set [find name="@@ADMIN_USER@@"] group=full password="@@ADMIN_PASS@@" disabled=no
  }
  :local kf [/file find name~"hap_deploy.pub\$"]
  :if ([:len $kf] > 0 and [:len [/user ssh-keys find user="@@ADMIN_USER@@"]] = 0) do={
    :do { /user ssh-keys import public-key-file=[/file get ($kf->0) name] user="@@ADMIN_USER@@" } \
      on-error={ :log warning "hap: ssh key import failed" }
  }
}
