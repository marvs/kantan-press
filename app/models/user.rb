class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  # class_name, because Rails makes "autosafe" of the singular.
  has_many :post_autosaves, class_name: "PostAutosave", dependent: :delete_all

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  # Blank is stored as nil, so "no display name" has one representation and the
  # byline's fallback is a plain presence check.
  normalizes :display_name, with: ->(name) { name.strip.presence }

  # The unique index already refuses a duplicate address; this turns the clash
  # into a form error on the profile page rather than a RecordNotUnique 500.
  validates :email_address, presence: true, uniqueness: true
  validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP, message: "must look like name@example.com" },
                            allow_blank: true
  validates :display_name, length: { maximum: 100 }

  # The author's name as readers see it: on posts, through the theme, and in the
  # feed. The fallback is what bylines showed before display names existed. It
  # is never the whole address — that would publish the sign-in email.
  def byline = display_name || email_address.to_s.split("@").first
end
