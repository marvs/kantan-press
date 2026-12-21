module Comments
  # One page of the admin's Trash, a thread to a group: each trashed comment
  # whose parent is not in the Trash, followed by its trashed replies in thread
  # order. Restore and Delete forever start from a group's first comment, so
  # the page never offers to restore a reply out of its thread. Delete forever
  # takes the whole group. Restore takes what went into the Trash with the
  # first comment: a reply trashed before it then forms a group of its own.
  #
  # It pages by group, newest trash first, so a thread never splits across two
  # pages. It reads three columns of every trashed comment to build the groups,
  # then loads whole rows only for the groups on the page.
  class TrashList
    Group = Data.define(:entries) do
      def comment = entries.first.comment
      def replies = entries.drop(1)
    end
    Result = Data.define(:groups, :total_pages)

    def self.call(page:, per_page:) = new(page:, per_page:).call

    def initialize(page:, per_page:)
      @page = page
      @per_page = per_page
    end

    def call
      rows = Comment.trashed.pluck(:id, :parent_id, :trashed_at)
      groups = group_ids(rows)
      on_page = groups.slice((@page - 1) * @per_page, @per_page) || []

      comments = Comment.where(id: on_page.flatten).includes(:post).index_by(&:id)
      Result.new(
        groups: on_page.map { |ids| Group.new(entries: ThreadOrder.call(comments.values_at(*ids))) },
        total_pages: (groups.size / @per_page.to_f).ceil
      )
    end

    private
      # Arrays of ids, one a group, the group's first comment first.
      def group_ids(rows)
        trashed = rows.to_h { |id, parent_id, trashed_at| [ id, [ parent_id, trashed_at ] ] }
        children = rows.group_by { |_, parent_id, _| parent_id }.transform_values { |r| r.map(&:first) }
        heads = trashed.keys.reject { |id| trashed.key?(trashed[id].first) }

        seen = Set.new
        groups = heads.map { |head| collect(head, children, seen) }
        # A parent loop has no head: every comment in it has a trashed parent.
        trashed.each_key { |id| groups << collect(id, children, seen) unless seen.include?(id) }

        groups.sort_by { |ids| [ trashed[ids.first].last, ids.first ] }.reverse
      end

      def collect(id, children, seen)
        return [] unless seen.add?(id)

        [ id ] + children.fetch(id, []).flat_map { |child| collect(child, children, seen) }
      end
  end
end
