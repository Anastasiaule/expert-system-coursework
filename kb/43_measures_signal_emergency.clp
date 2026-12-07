;;; 43_measures_signal_emergency.clp — отказ светофора и проезд спецтранспорта

(defrule M50-sf-repair "Отказ светофорного объекта — вызвать аварийную бригаду"
   (input (name event) (value signal-failure))
   =>
   (assert (recommend (measure M-SIGNAL-REPAIR) (priority 1)
      (reason "Работоспособность светофора должна быть восстановлена как можно быстрее"))))

(defrule M51-sf-manual "Отказ светофора при высокой загрузке — ручное регулирование"
   (input (name event) (value signal-failure))
   (derived (name saturation) (value saturated|overload|blocked))
   =>
   (assert (recommend (measure M-MANUAL) (priority 1)
      (reason "При насыщенном потоке перекрёсток без светофора не справится с конфликтами — нужен регулировщик"))))

(defrule M52-sf-manual-peak "Отказ светофора в час пик — ручное регулирование"
   (input (name event) (value signal-failure))
   (input (name period) (value peak))
   =>
   (assert (recommend (measure M-MANUAL) (priority 1)
      (reason "В час пик перекрёсток без регулирования быстро блокируется"))))

(defrule M53-sf-flash "Отказ светофора при невысокой загрузке — жёлтое мигание и знаки приоритета"
   (input (name event) (value signal-failure))
   (derived (name saturation) (value stable|pre))
   =>
   (assert (recommend (measure M-SIGNAL-FLASH) (priority 1)
      (reason "При невысокой загрузке перекрёсток может работать как нерегулируемый по знакам приоритета"))))

(defrule M54-sf-police "Отказ светофора на магистрали — экипаж ДПС"
   (input (name event) (value signal-failure))
   (input (name road-category) (value magistral-city|magistral-district))
   =>
   (assert (recommend (measure M-POLICE) (priority 2)
      (reason "На магистральной улице регулирование на время ремонта выполняет сотрудник ДПС"))))

(defrule M55-em-corridor-lane "Спецтранспорт на многополосной дороге — образовать «коридор»"
   (input (name event) (value emergency))
   (input (name lanes-total) (value ?t&:(>= ?t 2)))
   =>
   (assert (recommend (measure M-CORRIDOR-LANE) (priority 1)
      (reason "При двух и более полосах «коридор» между рядами — самый быстрый путь для спецтранспорта"))))

(defrule M56-em-green "Спецтранспорт через светофоры при наличии АСУДД — «зелёная улица»"
   (input (name event) (value emergency))
   (input (name asudd) (value yes))
   =>
   (assert (recommend (measure M-CORRIDOR) (priority 1)
      (reason "АСУДД позволяет заранее включить зелёный по маршруту следования"))))

(defrule M57-em-escort "Спецтранспорт в плотном потоке без АСУДД — сопровождение ДПС"
   (input (name event) (value emergency))
   (input (name asudd) (value no))
   (derived (name saturation) (value saturated|overload|blocked))
   =>
   (assert (recommend (measure M-ESCORT) (priority 1)
      (reason "Без управления светофорами в плотном потоке спецтранспорту нужен патрульный автомобиль впереди"))))

(defrule M58-em-single-lane "Спецтранспорт на однополосной дороге с затором — информировать водителей и регулировать"
   (input (name event) (value emergency))
   (input (name lanes-total) (value 1))
   (derived (name saturation) (value saturated|overload|blocked))
   =>
   (assert (recommend (measure M-MANUAL) (priority 1)
      (reason "На одной полосе «коридор» не образовать — пропуск обеспечивает регулировщик"))))
