class Api::V1::ReservationsController < ApplicationController
  include Filterable
  before_action :authenticate_user!
  before_action :set_reservation, only: %i[ show update destroy ]

  # GET /reservations
  def index
    @reservations = policy_scope(Reservation)
                      .includes(user: User::LISTING_PRELOADS,
                                class_space: [], class_session: ClassSession::LISTING_PRELOADS)
                      .order(created_at: :desc, id: :desc)
    # Las canceladas se conservan, pero solo se listan si se piden.
    @reservations = @reservations.active unless params[:include_cancelled].to_s == "true"

    # Apply filters via service
    @reservations = ::Filters::ReservationsFilter.call(@reservations, filter_params)

    # Apply pagination
    @reservations = paginate_collection(@reservations, page: params[:page], per_page: params[:per_page])

    authorize @reservations
    render json: {
      reservations: serialize_collection(@reservations, Api::V1::ReservationSerializer),
      pagination: pagination_metadata(@reservations)
    }
  end

  # GET /reservations/1
  def show
    authorize @reservation
    render json: @reservation, serializer: Api::V1::ReservationSerializer
  end

  # POST /reservations
  def create
    @reservation = Reservation.new(reservation_params.merge(paid_with: "manual"))
    authorize @reservation
    if @reservation.save
      render json: @reservation, status: :created, serializer: Api::V1::ReservationSerializer
    else
      render json: @reservation.errors, status: :unprocessable_entity
    end
  end

  # PATCH/PUT /reservations/1
  def update
    authorize @reservation
    # El estado solo cambia con DELETE, que aplica las reglas de cancelación.
    if @reservation.update(reservation_params)
      render json: @reservation, serializer: Api::V1::ReservationSerializer, status: :ok
    else
      render json: @reservation.errors, status: :unprocessable_entity
    end
  end

  # DELETE /reservations/1
  def destroy
    authorize @reservation
    result = Reservations::CancelService.new(reservation: @reservation, cancelled_by: @current_user).call
    if result[:success]
      render json: { message: "Reserva cancelada correctamente" }, status: :ok
    else
      render json: { error: result[:message] }, status: :unprocessable_entity
    end
  rescue => e
    Rails.logger.error "Error al cancelar reserva: #{e.message}"
    render json: { error: "Error al cancelar la reserva" }, status: :unprocessable_entity
  end

  # POST /reservations/create_with_payment
  def create_with_payment
    authorize Reservation, :create_with_payment?
    service = Reservations::CreateWithPaymentService.new(
      class_session_id: params[:class_session_id],
      user: @current_user,
      class_space_id: params[:class_space_id],
      coupon_code: params[:coupon_code] || nil
    )
    result = service.call
    if result[:success]
      render json: { client_secret: result[:client_secret] }, status: :ok
    else
      render json: { error: result[:message] }, status: :unprocessable_entity
    end
  end


  private
    # Use callbacks to share common setup or constraints between actions.
    def set_reservation
      @reservation = Reservation.find(params[:id])
    end

    def filter_params
      params.permit(:user_id, :class_session_id, :class_space_id, :date_from, :date_to, :active)
    end

    # Only allow a list of trusted parameters through.
    def reservation_params
      params.require(:reservation).permit(:user_id, :class_session_id, :class_space_id)
    end
end
