;;; 44_measures_mass_event.clp — массовые мероприятия

(defrule M60-mass-plan "Массовое мероприятие — согласовать временную схему ОДД"
   (input (name event) (value mass-event))
   =>
   (assert (recommend (measure M-PLAN) (priority 1)
      (reason "Мероприятие планируется заранее — схема перекрытий и объездов утверждается до его начала"))))

(defrule M61-mass-pedestrian "Массовое мероприятие — выделить пешеходные зоны"
   (input (name event) (value mass-event))
   =>
   (assert (recommend (measure M-PEDESTRIAN) (priority 1)
      (reason "Основная угроза — смешение пешеходных и транспортных потоков на подходах"))))

(defrule M62-mass-parkride "Мероприятие на магистрали — перехватывающие парковки"
   (input (name event) (value mass-event))
   (input (name road-category) (value magistral-city|magistral-district))
   =>
   (assert (recommend (measure M-PARKRIDE) (priority 3)
      (reason "Часть посетителей приедет на личном транспорте — его нужно остановить до зоны мероприятия"))))

(defrule M63-mass-transit "Массовое мероприятие — усилить и перенаправить общественный транспорт"
   (input (name event) (value mass-event))
   =>
   (assert (recommend (measure M-TRANSIT) (priority 2)
      (reason "Общественный транспорт — основной способ доставки посетителей при перекрытии улиц"))))

(defrule M64-mass-info "Массовое мероприятие — заранее оповестить о перекрытиях"
   (input (name event) (value mass-event))
   =>
   (assert (recommend (measure M-INFO) (priority 2)
      (reason "О перекрытиях сообщают заранее, чтобы транзитный поток ушёл на другие маршруты"))))
