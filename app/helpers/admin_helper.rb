module AdminHelper
  # The admin's line icons, by name: the path of each on a 24 by 24 grid. How
  # they are drawn is in admin.css, under .icon.
  ICONS = {
    posts: "M5 3.5h10l4 4v13H5zM15 3.5v4h4M8.5 12h7M8.5 16h5",
    media: "M3.5 5h17v14h-17zM3.5 16l5-5 4.5 4.5 2.5-2.5 5 5M15.5 9.5h.01",
    comments: "M4 5h16v11h-8l-4.5 4v-4H4z",
    themes: "M3.5 4.5h17v15h-17zM3.5 9.5h17M9.5 9.5v10",
    import: "M12 3.5v11M7.5 10l4.5 4.5 4.5-4.5M4 16.5v4h16v-4",
    settings: "M4 7h9M17 7h3M15 5v4M4 12h3M11 12h9M9 10v4M4 17h11M19 17h1M17 15v4",
    plus: "M12 5v14M5 12h14",
    back: "M14.5 5.5L8 12l6.5 6.5",
    more: "M5 12h.01M12 12h.01M19 12h.01"
  }.freeze

  # Always beside words that say the same, so a screen reader skips it.
  def admin_icon(name)
    tag.svg(tag.path(d: ICONS.fetch(name)), class: "icon icon-#{name}",
            width: 20, height: 20, viewBox: "0 0 24 24", aria: { hidden: true })
  end

  # One link in the rail. section is the name of the controller behind it, which
  # is how a page inside a section, such as the editor, still marks it.
  def rail_link(label, path, section, icon: nil)
    link_to safe_join([ (admin_icon(icon) if icon), label ].compact), path,
            class: "rail__link", aria: { current: ("page" if controller_name == section) }
  end

  # One tab above a list, with how many rows it has.
  def list_tab(label, count, path, current:)
    link_to "#{label} #{number_with_delimiter(count)}", path, aria: { current: ("page" if current) }
  end

  # When something happened, as a person would say it, and the date once that
  # says more. For a time in the past. It counts whole days back from now, not
  # dates: a date changes at midnight, and what someone typed five minutes ago
  # would be from "yesterday".
  def friendly_time(time)
    days = ((Time.current - time) / 1.day).floor

    case days
    when ..0 then "#{time_ago_in_words(time)} ago"
    when 1 then "yesterday"
    when 2..6 then "#{days} days ago"
    when 7..13 then "last week"
    else l(time.to_date, format: :long)
    end
  end

  # How a draft starts, to tell one from another. A mark ends a sentence only
  # with a space after it, or "Ruby 4.0" and "example.com" would.
  def first_sentence(text)
    return "No text yet." if text.blank?

    (text[/\A.+?[.!?…](?=\s|\z)/] || text).truncate(140, separator: " ", omission: "…")
  end

  # draft, published or scheduled: see Post#live?.
  def post_state(post) = post.scheduled? ? "scheduled" : post.status

  # A status in words, with a dot that shows it from afar.
  def status_dot(status, label = status.to_s.humanize)
    tag.span(label, class: "status status-#{status}")
  end

  # A field of a form that has no record behind it: its name, the field, and a
  # line that says what it is for, or what is wrong with it. type is a method of
  # the form builder. With choices it is a select, and options are those of
  # form.select. An error comes without its full stop, as Rails writes one.
  def field_with_note(form, name, label, type: :text_field, choices: nil, hint: nil, error: nil, **options)
    note_id = form.field_id(name, :note)
    note = error ? tag.p("#{error}.", id: note_id, class: "field-error") : (tag.p(hint, id: note_id, class: "hint") if hint)
    attributes = { class: "control", aria: { describedby: (note_id if note), invalid: ("true" if error) } }
    field = choices ? form.select(name, choices, options, attributes) : form.public_send(type, name, **attributes, **options)

    tag.div(safe_join([ form.label(name, label), field, note ].compact), class: "field")
  end

  # The time zone of the page, or another one, as people name it: "Manila".
  def zone_place(zone = Time.zone) = KantanPress::TimeZones.place(zone.name)

  # For a select: the cities of each part of the world, by name.
  def time_zone_choices
    KantanPress::TimeZones.names.group_by { |name| name.split("/").first }.transform_values do |names|
      names.map { |name| [ KantanPress::TimeZones.place(name), name ] }.sort
    end
  end

  # The line in the editor's bar. saved is Post#as_saved, or nil for a post that
  # is not created yet.
  def editor_status(saved)
    return status_dot("draft", "New post") unless saved

    date = l(saved.published_at.to_date, format: :long) if saved.published_at
    case post_state(saved)
    when "published"
      status_dot("published", tag.span(safe_join([ "Published ", tag.span(date, class: "editor-bar__date") ])))
    when "scheduled" then status_dot("scheduled", "Scheduled for #{date}")
    else status_dot("draft")
    end
  end

  # The line above the text when the editor opens with a PostAutosave. saved is
  # as in editor_status. post_autosave.js takes the time out with the next
  # autosave, because the bar has the time of that one.
  def unsaved_changes_note(autosave, saved)
    at = friendly_time(autosave.updated_at)
    age = ->(text) { tag.span(text, data: { autosave_age: true }) }
    return safe_join([ "This post is not created yet.", age.(" It was autosaved #{at}.") ]) unless saved

    safe_join([ "Unsaved changes", age.(", autosaved #{at}"), ".",
                (" Readers see them after you save the post." if saved.live?),
                (" The post has changed since you started them." if autosave.outdated?) ].compact)
  end

  # What the form tells post_autosave.js. key is what the autosave is for, as
  # Admin::PostAutosavesController reads it. The script sends what is typed to
  # that address, with the fields that the page opened with, unsaved. For a new
  # post it puts the token in the page's own address, so a reload finds it.
  def autosave_data(key, saved, autosave)
    { autosave_url: admin_post_autosave_path(**key, time_zone: Time.zone.name), autosave_kept: autosave&.fields.to_h.keys.to_json,
      autosave_live: (true if saved&.live?), autosave_address: (new_admin_post_path(autosave: key[:token]) if key[:token]) }.compact
  end

  # What stands where the picture will be, for a file the import has not fetched.
  def media_waiting_text(item) = item.failed? ? "Download failed" : "Waiting to download"

  # The picture of a file, or a word in its place.
  def media_picture(item, **options)
    return media_waiting_text(item) unless item.stored?
    return File.extname(item.filename).delete(".").upcase.presence || "File" unless item.image?

    image_tag item.url, **options
  end

  # A file's own address, to open or to copy. It starts with the address of the
  # media host, which only the operator sets, so the link needs no SafeUrl.
  def media_address(item) = link_to(item.url, item.url, target: "_blank", rel: "noopener")

  def media_month(item) = l(item.month, format: "%B %Y")

  IMAGES_TO_CHOOSE_FROM = 300

  # The images the editor's dialog offers: the newest, and the post's own however
  # old it is. Without a radio button for that one, the dialog would show the post
  # as having none of these.
  def images_to_choose_from(post)
    newest = MediaItem.stored.images.recent.limit(IMAGES_TO_CHOOSE_FROM).to_a
    own = post.featured_media_item

    own.nil? || !own.stored? || newest.include?(own) ? newest : [ own, *newest ]
  end

  # The same question in the list and in the editor. It names what is deleted
  # with the post. unsaved: whether the author has a PostAutosave of it.
  def delete_post_confirm(post, comments:, unsaved:)
    all = [ "“#{post.title}”", ("its unsaved changes" if unsaved), ("its #{pluralize(comments, "comment")}" if comments.positive?) ]

    "Delete #{all.compact.to_sentence} permanently?"
  end

  # The line under a theme's name.
  def theme_note(bundle, active:)
    origin = bundle.builtin? ? "ships with Kantan Press" : theme_author(bundle)

    safe_join([ active ? "Active theme" : "Not active", "version #{bundle.version}", origin ].compact, ", ")
  end

  # author_url is from theme.json, and an uploaded theme is untrusted: SafeUrl
  # lets only http and https through.
  def theme_author(bundle)
    return if bundle.author.blank?

    address = KantanPress::SafeUrl.call(bundle.author_url)
    name = address ? link_to(bundle.author, address, rel: "noopener noreferrer", target: "_blank") : bundle.author
    safe_join([ "by ", name ])
  end

  # The number of held comments, on the Comments link of every admin page, so
  # a new comment that waits for approval is seen at once. A held comment in
  # the Trash does not count. The leading space keeps "Comments 3 held" apart
  # for a screen reader.
  def held_comments_badge
    held = Comment.held.count
    return if held.zero?

    safe_join([ " ", tag.span(class: "rail__badge", title: pluralize(held, "held comment")) do
      safe_join([ held, tag.span(" held", class: "visually-hidden") ])
    end ])
  end

  # Delete forever takes the replies too, so the question counts them.
  def delete_forever_confirm(replies)
    what = replies.zero? ? "this comment" : "this comment and its #{pluralize(replies, "reply")}"
    "Delete #{what} forever? You cannot undo this."
  end

  # A comment in the admin, as the post page reads it: the post page treats a
  # comment as HTML, so an imported "[&#8230;]" shows there as "[…]". Tags stay
  # as text, so the admin still sees markup a reader typed, such as a spammer's
  # link. The view escapes the result.
  #
  # Many empty lines in a row become one, or a spammer's comment could push the
  # others off the screen.
  def comment_text(content) = KantanPress::DecodeEntities.call(content).strip.gsub(/\s*\n\s*\n\s*/, "\n\n")

  # What an import counts, as the rest of the admin calls it: WordPress says
  # categories and attachments. In the order that the pages list them.
  IMPORTED = { "posts" => "post", "media" => "file", "comments" => "comment", "categories" => "topic", "tags" => "tag",
               "redirects" => "redirect" }.freeze

  IMPORT_OUTCOMES = { "created" => "new", "updated" => "updated", "existing" => "already there", "failed" => "failed" }.freeze

  # The notice after an upload says "queued", so its state is not "pending".
  def import_status(import) = status_dot(import.status, import.pending? ? "Queued" : import.status.humanize)

  def import_duration(import)
    seconds = import.duration.round

    seconds.zero? ? "less than a second" : pluralize(seconds, "second")
  end

  # import.stats, with the admin's own name for each kind.
  def import_tallies(import)
    order = IMPORTED.keys
    sorted = import.stats.sort_by { |kind, _| order.index(kind) || order.size }
    sorted.map { |kind, counts| [ IMPORTED.fetch(kind) { kind.singularize }, counts ] }
  end

  # What an import added, or nil when it has not counted anything.
  def import_summary(import)
    return if import.stats.blank?

    import_tallies(import).filter_map do |name, counts|
      created = counts["created"].to_i
      pluralize(created, name) if created.positive?
    end.join(", ").presence || "Nothing new"
  end

  # One kind of thing on the page of an import: "151 new, 3 updated".
  def import_outcomes(counts)
    IMPORT_OUTCOMES.filter_map do |outcome, words|
      "#{counts[outcome]} #{words}" if counts[outcome].to_i.positive?
    end.join(", ").presence || "Nothing new"
  end
end
