;;; 60_bus_lane.clp — пример модуля расширения базы знаний.
;;; Добавляет новую меру и два правила. Чтобы подключить модуль, скопируйте
;;; файл в kb/user/ или загрузите его на вкладке «База знаний».

(deffacts bus-lane-measure
   (measure (id M-BUS-LANE) (category traffic) (title "Открыть выделенную полосу для всех ТС")
      (description "Временно разрешить движение всех ТС по полосе для маршрутных ТС (снять действие знака 5.14)")
      (norm "ПДД п. 18.2")))

(defrule X01-bus-lane-open "При заторе и наличии выделенной полосы её временно открывают для всех ТС"
   (input (name public-transport) (value yes))
   (derived (name saturation) (value overload|blocked))
   (derived (name blockage) (value partial))
   =>
   (assert (recommend (measure M-BUS-LANE) (priority 2)
      (reason "Выделенная полоса даёт дополнительную полосу на время события"))))

(defrule X02-bus-lane-vs-transit "Полосу для ОТ не открывают, если по ней проходит изменённый маршрут ОТ"
   (declare (salience -50))
   (recommend (measure M-TRANSIT))
   ?r <- (recommend (measure M-BUS-LANE))
   =>
   (retract ?r)
   (assert (suppressed (measure M-BUS-LANE) (reason "Выделенная полоса нужна перенаправленному общественному транспорту"))))
