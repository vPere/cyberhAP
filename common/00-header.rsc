# Runs right after reset-configuration: wait until interfaces exist.
{
  :local i 0
  :while (((([:len [/interface ethernet find]] < 4) or ([:len [/interface wireless find]] < 1))) and ($i < 90)) do={
    :delay 1s
    :set i ($i + 1)
  }
  :delay 5s
  :log info "hap: applying profile @@PROFILE@@ build @@BUILD_ID@@"
}
