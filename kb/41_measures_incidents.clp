;;; 41_measures_incidents.clp — меры при ДТП и остановке неисправного ТС

(defrule M30-dtp-ems "ДТП с пострадавшими — вызвать скорую помощь"
   (input (name event) (value dtp))
   (input (name victims) (value yes))
   =>
   (assert (recommend (measure M-EMS) (priority 1)
      (reason "Есть пострадавшие: первоочередная задача — медицинская помощь"))))

(defrule M31-dtp-police-victims "ДТП с пострадавшими — вызвать ДПС, ТС не перемещать"
   (input (name event) (value dtp))
   (input (name victims) (value yes))
   =>
   (assert (recommend (measure M-POLICE) (priority 1)
      (reason "ДТП с пострадавшими оформляется только сотрудниками ДПС, ТС до их прибытия не перемещают"))))

(defrule M32-dtp-clear "ДТП без пострадавших — освободить проезжую часть после фотофиксации"
   (input (name event) (value dtp))
   (input (name victims) (value no))
   (input (name hazard) (value no))
   (derived (name blockage) (value partial|full))
   =>
   (assert (recommend (measure M-CLEAR) (priority 1)
      (reason "Пострадавших нет — по п. 2.6.1 ПДД участники обязаны освободить проезжую часть, если создаются помехи"))))

(defrule M33-dtp-police-long "Затяжное ДТП — нужен экипаж ДПС для регулирования"
   (input (name event) (value dtp))
   (input (name duration) (value medium|long))
   (derived (name impact) (value high|critical))
   =>
   (assert (recommend (measure M-POLICE) (priority 2)
      (reason "Событие затягивается при высоком влиянии на поток — нужен экипаж ДПС для управления движением"))))

(defrule M34-tow "ДТП или неисправное ТС заблокировали полосу надолго — вызвать эвакуатор"
   (input (name event) (value dtp|breakdown))
   (derived (name blockage) (value partial|full))
   (input (name duration) (value medium|long))
   =>
   (assert (recommend (measure M-TOW) (priority 2)
      (reason "ТС не может быть убрано своим ходом в течение 30 минут — требуется эвакуатор"))))

(defrule M35-breakdown-short "Короткая остановка неисправного ТС — техпомощь на месте"
   (input (name event) (value breakdown))
   (input (name duration) (value short))
   =>
   (assert (recommend (measure M-TOW) (priority 3)
      (reason "Неисправность устраняется на месте — достаточно техпомощи, эвакуатор держать в резерве"))))

(defrule M36-dtp-peak-clear "ДТП без пострадавших в час пик — освободить полосу немедленно"
   (input (name event) (value dtp))
   (input (name victims) (value no))
   (input (name period) (value peak))
   (derived (name saturation) (value overload|blocked|saturated))
   =>
   (assert (recommend (measure M-CLEAR) (priority 1)
      (reason "Каждая минута блокирования полосы в час пик добавляет сотни ТС в очередь"))))
