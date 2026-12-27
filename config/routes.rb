Rails.application.routes.draw do
  resource :session, only: [ :show, :new, :create, :destroy ]

  # A short address for the sign-in page. A redirect rather than a second route
  # to sessions#new, so the form keeps one address. Above the catch-all, so a
  # post can no longer take the slug "login".
  get "login", to: redirect("/session/new")

  namespace :admin do
    root to: "posts#index"

    resources :posts do
      member do
        patch :publish
        patch :unpublish
      end
    end

    # The editor's Preview button. One address for a saved post (?post_id=) and
    # for a new one. show only redirects; see the controller.
    resource :post_preview, only: [ :show, :create ]

    # What an author typed and did not save: for a saved post (?post_id=), or for
    # a new one (?token=).
    resource :post_autosave, only: [ :update, :destroy ]

    resources :media_items, only: [ :index, :show, :destroy ] do
      member { post :retry_fetch }
      collection do
        post :retry_all_failed
        post :upload
      end
    end

    resources :themes, only: [ :index, :create, :edit, :update, :destroy ], param: :slug do
      member { post :activate }
      # The site in this theme, for the frame on its settings page.
      resource :preview, only: :show, controller: "theme_previews"
    end

    resources :imports, only: [ :index, :new, :create, :show ]
    # Trash and Restore act on a whole thread. Destroy is Delete forever, and
    # refuses a comment that is not in the Trash.
    resources :comments, only: [ :index, :update, :destroy ] do
      member do
        patch :trash
        patch :restore
      end
    end

    resource :settings, only: [ :show, :update ]

    # The signed-in user's own account. update saves the display name; the
    # email and the password each have an action of their own because each
    # asks for the current password and does something different on success.
    resource :profile, only: [ :show, :update ] do
      patch :email
      patch :password
    end

    # Its own resource rather than another settings field: a file upload needs
    # a multipart form of its own, and removal needs a verb the settings form
    # does not have.
    resource :favicon, only: [ :create, :destroy ]
  end

  get "up" => "rails/health#show", as: :rails_health_check

  # The PWA files Rails renders from app/views/pwa. Declared here for the same
  # reason as the theme assets below: without a route of their own, a browser
  # that already has a service worker registered for this origin re-fetches
  # /service-worker on every navigation, falls through to the catch-all and
  # raises RecordNotFound. The cost is that a post can no longer take either of
  # these two slugs.
  #
  # defaults: pins the format the way the feed route does. Without it the
  # extensionless path is negotiated as HTML and the .js/.json templates are
  # never found.
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker,
      defaults: { format: :js }
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest,
      defaults: { format: :json }

  # Theme assets. Declared before the public section because the catch-all
  # further down would otherwise swallow it. format: false keeps ".css" as part
  # of the path rather than letting Rails read it as a response format.
  get "themes/:slug/assets/*path", to: "theme_assets#show", as: :theme_asset,
      constraints: { slug: /[a-z0-9][a-z0-9\-]*/ }, format: false

  # Themes put screenshot.png at their root, as WordPress themes do, so it is
  # not reachable through the assets route above.
  get "themes/:slug/screenshot", to: "theme_assets#screenshot", as: :theme_screenshot,
      constraints: { slug: /[a-z0-9][a-z0-9\-]*/ }, format: false

  # --- public site ----------------------------------------------------------
  root "posts#index"

  get "feed", to: "posts#feed", defaults: { format: :atom }, as: :feed

  # The sitemap search engines read. Unlike the routes above it costs no slug:
  # format: false makes ".xml" part of the literal path, so only /sitemap.xml
  # matches and /sitemap is still free for a post.
  get "sitemap.xml", to: "sitemaps#show", as: :sitemap,
      format: false, defaults: { format: :xml }

  # Article search. Above the catch-all like everything else in this section;
  # the cost is that a post can no longer take the slug "search".
  resource :search, only: [ :show ]

  # An uploaded favicon, which lives under storage/ rather than public/ and so
  # needs a controller to reach it. Above the catch-all, at the same cost.
  get "favicon", to: "favicons#show", as: :favicon

  # A reader's comment on a post. A form endpoint, not a page, so it sits
  # outside the trailing-slash block below and its helper builds no slash. POST
  # only and two segments deep, so it costs no post slug.
  post ":slug/comments", to: "comments#create", as: :post_comments,
       constraints: { slug: %r{[^/.]+} }

  # Posts and archives keep WordPress's trailing slash, so a page that moved
  # here changed its domain and nothing else. This block is the one place that
  # decides it: a route default reaches every named helper (post_path,
  # category_url, the drops and Liquid filters, the sitemap, the feed), and
  # Rails appends the slash when it builds the URL. Each controller redirects
  # the slash-less form with CanonicalPath.
  #
  # The side effect is params[:trailing_slash] = true on these routes. Nothing
  # reads it.
  defaults trailing_slash: true do
    get "category/:slug", to: "categories#show", as: :category
    get "tag/:slug", to: "tags#show", as: :tag

    # Monthly archives, matching WordPress's /YYYY/MM/ sidebar links.
    get "/:year/:month", to: "archives#show",
        constraints: { year: /\d{4}/, month: /\d{1,2}/ }, as: :archive

    # Catch-all for post and page slugs. Declared late so it can't shadow
    # anything above it, and constrained so it never swallows asset paths.
    get "/:slug", to: "posts#show", as: :post, constraints: { slug: %r{[^/.]+} }
  end

  # Deeper legacy paths — WordPress date-based permalinks, attachment pages —
  # get one last chance to resolve through the redirect table.
  get "*path", to: "redirects#show", constraints: { path: %r{[^.]+} }
end
