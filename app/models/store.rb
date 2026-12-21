# == Schema Information
#
# Table name: stores
#
#  created_at :datetime         not null
#  id         :bigint           not null, primary key
#  name       :string           not null
#  notes      :text
#  private    :boolean          default(FALSE), not null
#  slug       :string           not null
#  updated_at :datetime         not null
#  user_id    :bigint           not null
#  viewed_at  :datetime         not null
#
# Indexes
#
#  index_stores_on_user_id_and_name  (user_id,name) UNIQUE
#  index_stores_on_user_id_and_slug  (user_id,slug) UNIQUE
#
class Store < ApplicationRecord
  belongs_to :user
  has_many :item_availabilities, dependent: :destroy, inverse_of: :store
  has_many :items, through: :item_availabilities
  has_many :store_section_configurations, dependent: :destroy

  scope(
    :with_grocery_data,
    -> do
      includes(
        { items: :item_availabilities },
        store_section_configurations: [
          { store_section_scheme: :store_sections },
          { item_section_assignments: :item_availability },
        ],
      )
    end,
  )

  validates :name, presence: true
  validates :name, uniqueness: { scope: :user_id }
  validates :private, inclusion: { in: [false, true] }
  validates :slug, presence: true, uniqueness: { scope: :user_id }
  validates :viewed_at, presence: true
  validate :slug_matches_name

  has_paper_trail

  class << self
    def with_eager_loading_for_destroy
      includes(
        :store_section_configurations,
        item_availabilities: :item_section_assignments,
      )
    end
  end

  private

  def slug_matches_name
    if name.present? && slug != name.parameterize
      errors.add(:slug, 'must match the name')
    end
  end
end
