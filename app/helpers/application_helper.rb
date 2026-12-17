module ApplicationHelper
  # The <link rel="icon"> for the layouts the app renders itself, falling back
  # to the mark that ships in public/ when nobody has uploaded one.
  #
  # Deliberately not called favicon_link_tag: Rails already defines a helper by
  # that name, and shadowing it would make every call site ambiguous about which
  # one it meant.
  def site_favicon_tag
    favicon = Branding::Favicon.current

    tag.link(rel: "icon",
             href: favicon&.url || "/icon.png",
             type: favicon&.content_type || "image/png")
  end

  # The one place that decides whether a visit is counted; the ERB layout and
  # ThemedRendering both ask it. Everyone with an account is an admin, so a
  # signed-in visit is the author looking at their own site.
  def google_analytics_tag
    Analytics::GoogleTag.call unless authenticated?
  end
end
