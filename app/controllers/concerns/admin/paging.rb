module Admin
  # One page of rows at a time, for the lists in the admin. The controller says
  # with list_path what the address of a page is, its own filter included, and
  # admin/shared/_pager prints the links.
  module Paging
    extend ActiveSupport::Concern

    included { helper_method :list_path }

    private
      # to_s, so a hand-made page[]=2 reads as page 1 rather than raising. The
      # upper limit is for a number too long for the database to read.
      def requested_page = params[:page].to_s.to_i.clamp(1, 1_000_000)

      # The rows of the requested page. Give it a scope with a full order, down to
      # the id, or a row can show on two pages or on none.
      def rows_of_page(scope, per_page)
        @page = requested_page
        @total_pages = (scope.count / per_page.to_f).ceil

        scope.offset((@page - 1) * per_page).limit(per_page)
      end

      # Removing the last row of the last page returns the admin to a page that is
      # no longer there. Call this at the end of the action to send them to the
      # new last page.
      def redirect_past_the_end
        last = [ @total_pages, 1 ].max
        redirect_to list_path(last) if @page > last
      end

      # For list_path: page one has no number in its address.
      def page_param(page) = (page if page > 1)
  end
end
