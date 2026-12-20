class Api::StoresController < Api::BaseController
  before_action :set_store, only: %i[destroy update]

  def index
    authorize(Store)

    spouse = current_user.spouse

    render_schema_json({
      own_stores:
        StoreSerializer.new(
          current_user.stores.with_grocery_data,
          params: { current_user: },
        ).as_json,
      spouse_stores:
        if spouse
          StoreSerializer.new(
            spouse.stores.where.not(private: true).with_grocery_data,
            params: { current_user: },
          ).as_json
        else
          []
        end,
    })
  end

  def create
    authorize(Store)
    @store = current_user.stores.build
    save_result =
      Stores::Save.new!(
        store: @store,
        attributes: store_params.merge(viewed_at: Time.current),
      ).run
    if save_result.success?
      render_schema_json(@store.serializer(current_user:), status: :created)
    else
      render json: { errors: @store.errors.full_messages }, status: :unprocessable_content
    end
  end

  def update
    authorize(@store)
    save_result =
      Stores::Save.new!(store: @store, attributes: store_params).run
    if save_result.success?
      render_schema_json(@store.serializer(current_user:))
    else
      render json: { errors: @store.errors.to_hash }, status: :unprocessable_content
    end
  end

  def destroy
    authorize(@store)
    Stores::Destroy.run!(store: @store)
    head(:no_content)
  end

  private

  def set_store
    @store = current_user.stores.with_grocery_data.find_by(id: params['id'])
    if @store.nil?
      head(:not_found)
    end
  end

  def store_params
    params.
      expect(store: %i[name notes private viewed_at])
  end
end
